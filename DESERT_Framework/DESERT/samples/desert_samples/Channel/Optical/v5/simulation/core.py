#!/usr/bin/env python3
"""Launch DESERT runs and turn their counters into study metrics."""

from __future__ import annotations

import concurrent.futures
import math
import os
import re
import shutil
import subprocess
from pathlib import Path

import numpy as np
import pandas as pd

import design

SIM_DIR = Path(__file__).resolve().parent
SAMPLE_ROOT = SIM_DIR.parent
DATA = SAMPLE_ROOT / "data"
RAW = DATA / "raw"
FIGURES = SAMPLE_ROOT / "figures"
SCENARIOS = SIM_DIR / "scenarios"


def find_build() -> Path:
    for parent in (SAMPLE_ROOT, *SAMPLE_ROOT.parents):
        candidate = parent / "DESERT_buildCopy_LOCAL"
        if (candidate / "bin" / "ns").is_file():
            return candidate
    raise FileNotFoundError(
        "DESERT_buildCopy_LOCAL/bin/ns not found; build or install DESERT "
        "first (see DESERT_Framework/Installer/INSTALL.md)")


BUILD = find_build()
NS = BUILD / "bin" / "ns"
NS_ENV = os.environ.copy()
NS_ENV["PATH"] = f"{BUILD / 'bin'}:{NS_ENV.get('PATH', '')}"
NS_ENV["LD_LIBRARY_PATH"] = (
    f"{BUILD / 'lib'}:{NS_ENV.get('LD_LIBRARY_PATH', '')}")

SENT_RE = re.compile(r"^sent_packets:\s*(\d+)$", re.MULTILINE)
RECEIVED_RE = re.compile(r"^received_packets:\s*(\d+)$", re.MULTILINE)
FTT_RE = re.compile(r"^ftt_mean_s:\s*([-+0-9.eE]+)$", re.MULTILINE)
FTTSTD_RE = re.compile(r"^ftt_std_s:\s*([-+0-9.eE]+)$", re.MULTILINE)
SIM_RE = re.compile(r"^sim_([a-z0-9_]+):\s*(\S+)\s*$", re.MULTILINE)
NODE_RE = re.compile(
    r"^\s*node (\d+): mac_tx=(\d+)\s+mac_rx=(\d+)\s+"
    r"up_rx=(\d+)\s+q_final=(\d+)\s*$", re.MULTILINE)
MODEM_RE = re.compile(
    r"^\s*modem (\d+) node=(\d+) face=(up|down) mac=(\d+)\s+"
    r"tx=(\d+)\s+rx=(\d+)\s+up_rx=(\d+)\s+"
    r"ack_tx=(\d+)\s+ack_rx=(\d+)\s+"
    r"q=(\d+)\s+drop_tx=(\d+)\s+err_rx=(\d+)\s*$", re.MULTILINE)


def t_crit_95(df: int) -> float:
    table = {
        1: 12.706, 2: 4.303, 3: 3.182, 4: 2.776, 5: 2.571, 6: 2.447,
        7: 2.365, 8: 2.306, 9: 2.262, 10: 2.228, 11: 2.201, 12: 2.179,
        13: 2.160, 14: 2.145, 15: 2.131, 16: 2.120, 17: 2.110,
        18: 2.101, 19: 2.093, 20: 2.086, 30: 2.042, 50: 2.009,
        100: 1.984,
    }
    if df in table:
        return table[df]
    if df <= 1:
        return 12.706
    if df >= 100:
        return 1.96
    keys = sorted(table)
    for lo, hi in zip(keys, keys[1:]):
        if lo <= df <= hi:
            f = (df - lo) / (hi - lo)
            return table[lo] * (1 - f) + table[hi] * f
    return 1.96


def ci95(values: pd.Series) -> float:
    values = values.dropna()
    if len(values) <= 1:
        return 0.0
    std = values.std(ddof=1)
    if not math.isfinite(std) or std == 0:
        return 0.0
    return t_crit_95(len(values) - 1) * std / math.sqrt(len(values))


def _float(value) -> float:
    try:
        return float(value)
    except (TypeError, ValueError):
        return math.nan


def _slug(case: dict) -> str:
    water = str(case.get("water", "acoustic")).replace(" ", "_")
    return (
        f"{case['sweep']}_{case['technology']}_{water}"
        f"_D{case['distance_m']:g}_N{case['n_hops']}"
        f"_B{case['packet_bytes']}_P{case['cbr_period_s']:.6g}"
        f"_s{case['seed']:02d}")


def _args(case: dict) -> list[str]:
    period = case["cbr_period_s"]
    packet = case["packet_bytes"]
    stop = case["stop_s"]
    seed = case["seed"]
    # depth is shared by both scenarios; the optical values below
    # default to the study constants so existing case builders are unchanged.
    depth = f"{case.get('depth_m', -10):g}"
    if case["technology"] == "acoustic":
        return [
            "0", f"{period:g}", str(packet), f"{case['distance_m']:g}",
            depth, f"{stop:g}", str(seed), "1",
        ]
    launch = case.get("phy_launch_power_w",
                      design.OPTICAL["phy_launch_power_w"])
    # The 11th positional value selects the optical CSMA/ALOHA mode
    # (1 = ACK + backoff, 0 = pure listen-spaced ALOHA).  Any explicit
    # CSMA timing overrides travel as trailing key=value pairs, which
    # the scenario parses after the positional list.
    args = [
        str(case["n_hops"] - 1), f"{period:g}", str(packet),
        f"{case['hop_m']:g}", depth, f"{stop:g}", str(seed), "1",
        f"{case['c']:g}",
        f"{launch:g}", str(int(case.get("ack_mode",
                                        design.OPTICAL["ack_mode"]))),
    ]
    for key, tag in (("listen_time_s", "listen_time"),
                     ("ack_timeout_s", "ack_timeout"),
                     ("wait_costant_s", "wait_costant"),
                     ("backoff_tuner", "backoff_tuner"),
                     ("max_tx_tries", "max_tx_tries")):
        if key in case and case[key] is not None:
            args.append(f"{tag}={case[key]:g}")
    return args


def _p95_delay(run_dir: Path) -> float:
    trace = run_dir / "tracefile_sink.txt"
    if not trace.is_file():
        return math.nan
    delays = []
    for line in trace.read_text(encoding="utf-8", errors="replace").splitlines():
        fields = line.split()
        if len(fields) < 2:
            continue
        now = _float(fields[0])
        created = _float(fields[1])
        delay = now - created
        if math.isfinite(delay) and 0.0 <= delay < 1.0e6:
            delays.append(delay)
    return float(np.percentile(delays, 95)) if delays else math.nan


def _energy(case: dict, data_tx_times: list[float], ack_tx_times: list[float],
            powered_s: float, delivered: int) -> dict:
    delivered_bits = delivered * case["packet_bytes"] * 8.0
    if case["technology"] == "acoustic":
        tx_w = design.ACOUSTIC["tx_power_w"]
        rx_w = design.ACOUSTIC["rx_power_w"]
    else:
        tx_w = design.OPTICAL["tx_electrical_w"]
        rx_w = design.OPTICAL["rx_power_w"]
    # _energy pairs the two lists modem by modem; a length mismatch would
    # silently truncate the sum, so it is refused loudly.
    assert len(data_tx_times) == len(ack_tx_times), (
        "per-modem DATA and ACK airtime lists must have equal length")
    # A transmitting modem draws the electrical TX power during its DATA
    # airtime AND during its MAC-acknowledgement airtime, and its
    # receive/idle draw for the rest of the powered window.  Both lists
    # hold one entry PER MODEM (DATA and ACK airtime of the same modem),
    # so the two must be paired, never concatenated: concatenating them
    # would bill each modem's idle floor twice.
    active = sum((data + ack) * tx_w
                 for data, ack in zip(data_tx_times, ack_tx_times))
    idle = sum(max(0.0, powered_s - data - ack) * rx_w
               for data, ack in zip(data_tx_times, ack_tx_times))
    # Every modem is powered for the whole run; a transmitting modem replaces
    # its receive/idle electrical draw with TX electrical draw during ttx.
    # The optical PHY's effective launch-power parameter is not used here.
    total = active + idle
    return {
        "modems": len(data_tx_times),
        "energy_active_j": active,
        "energy_idle_j": idle,
        "energy_total_j": total,
        "energy_per_bit_j": (total / delivered_bits
                             if delivered_bits > 0 else math.nan),
        "energy_per_bit_uj": (total / delivered_bits * 1e6
                              if delivered_bits > 0 else math.nan),
        "idle_floor_w": len(data_tx_times) * rx_w,
        "delivered_bits": delivered_bits,
    }


def run_case(case: dict, raw_root: Path) -> dict:
    run_dir = raw_root / _slug(case)
    shutil.rmtree(run_dir, ignore_errors=True)
    run_dir.mkdir(parents=True, exist_ok=True)
    scenario = (SCENARIOS / "acoustic_line.tcl"
                if case["technology"] == "acoustic"
                else SCENARIOS / "optical_line.tcl")
    command = [str(NS), str(scenario), *_args(case)]
    try:
        completed = subprocess.run(
            command, cwd=run_dir, env=NS_ENV, text=True,
            capture_output=True, timeout=900, check=False)
        output = completed.stdout + completed.stderr
        (run_dir / "ns.out").write_text(output, encoding="utf-8")
        if completed.returncode != 0:
            raise RuntimeError(f"ns exited with {completed.returncode}")

        sent = int(SENT_RE.search(output).group(1))
        received = int(RECEIVED_RE.search(output).group(1))
        ftt_match = FTT_RE.search(output)
        ftt_std_match = FTTSTD_RE.search(output)
        delay = _float(ftt_match.group(1)) if ftt_match else math.nan
        delay_std = (_float(ftt_std_match.group(1))
                     if ftt_std_match else math.nan)
        if received <= 0:
            delay = math.nan
            delay_std = math.nan

        sim = {}
        for key, value in SIM_RE.findall(output):
            sim[key] = _float(value) if re.fullmatch(
                r"[-+]?[0-9]*\.?[0-9]+(?:[eE][-+]?[0-9]+)?", value
            ) else value

        airtime = _float(sim.get("airtime_s"))
        ack_airtime = _float(sim.get("ack_airtime_s", 0.0))
        powered = _float(sim.get("end_s"))
        n_hops = int(sim.get("water_hops", case["n_hops"]))
        modems_from_sim = int(sim.get("modems", 2))

        data_tx_times = []
        ack_tx_times = []
        edge_pdrs = []
        data_tx_events = 0
        ack_tx_events = 0
        dropped_tx = 0
        errored_rx = 0
        if case["technology"] == "acoustic":
            nodes = {int(n): {"tx": int(tx), "rx": int(rx)}
                     for n, tx, rx, _, _ in NODE_RE.findall(output)}
            for node_id in sorted(nodes):
                data_tx_times.append(nodes[node_id]["tx"] * airtime)
                # NO-ACK baseline: the acoustic MAC never transmits
                # acknowledgements, but the pairing in _energy needs one
                # entry per modem in BOTH lists.
                ack_tx_times.append(0.0)
                data_tx_events += nodes[node_id]["tx"]
            if 0 in nodes and 1 in nodes and nodes[0]["tx"] > 0:
                edge_pdrs.append(nodes[1]["rx"] / nodes[0]["tx"])
        else:
            modems = {}
            for (mid, node, face, mac, tx, rx, up, ack_tx, ack_rx,
                 q, drop_tx, err_rx) in MODEM_RE.findall(output):
                modems[(int(node), face)] = {
                    "tx": int(tx), "rx": int(rx), "up_rx": int(up)}
                data_tx_times.append(int(tx) * airtime)
                ack_tx_times.append(int(ack_tx) * ack_airtime)
                data_tx_events += int(tx)
                ack_tx_events += int(ack_tx)
                dropped_tx += int(drop_tx)
                errored_rx += int(err_rx)
            for edge in range(n_hops):
                down = modems.get((edge, "down"), {})
                up_next = modems.get((edge + 1, "up"), {})
                # Per-edge DELIVERY ratio: packets the IP layer handed to
                # this edge's transmitting head vs packets the next head
                # accepted.  MAC-level retransmissions are excluded from
                # the denominator, so this stays a dup-free delivery
                # measure even under contention.
                forwarded = down.get("up_rx", 0)
                accepted = up_next.get("rx", 0)
                if forwarded:
                    edge_pdrs.append(accepted / forwarded)

        finite_edges = [v for v in edge_pdrs if math.isfinite(v)]
        delivered_bits = received * case["packet_bytes"] * 8.0
        traffic_s = case["stop_s"] - case.get("start_s", 0.1)
        energy = _energy(case, data_tx_times, ack_tx_times, powered,
                         received)
        row = {
            **case,
            "n_hops": n_hops,
            "relay_boxes": max(0, n_hops - 1),
            "modems": modems_from_sim,
            "sent_packets": sent,
            "received_packets": received,
            "pdr": received / sent if sent else math.nan,
            "goodput_bps": delivered_bits / traffic_s if traffic_s > 0 else math.nan,
            "offered_bps": (case["packet_bytes"] * 8.0
                            / case["cbr_period_s"]),
            "delay_mean_s": delay,
            "delay_std_s": delay_std,
            "delay_p95_s": _p95_delay(run_dir),
            "airtime_s": airtime,
            "frame_s": _float(sim.get("frame_duration_s")),
            "slot_s": _float(sim.get("slot_s")),
            "propagation_s": _float(sim.get("propagation_s")),
            "mac": sim.get("mac", "tdma"),
            "ack_mode": int(_float(sim.get("ack_mode", 0))),
            "ack_airtime_s": ack_airtime,
            "listen_time_s": _float(sim.get("listen_time_s")),
            "ack_timeout_s": _float(sim.get("ack_timeout_s")),
            "wait_costant_s": _float(sim.get("wait_costant_s")),
            "backoff_tuner": _float(sim.get("backoff_tuner")),
            "max_tx_tries": int(_float(sim.get("max_tx_tries", 0))),
            "rtt_mac_estimate_s": _float(sim.get("rtt_mac_estimate_s")),
            "total_backoff_times": int(_float(
                sim.get("total_backoff_times", 0))),
            "mean_backoff_s": _float(sim.get("mean_backoff_s")),
            "tx_events": data_tx_events,
            "ack_tx_events": ack_tx_events,
            "dropped_tx_events": dropped_tx,
            "errored_rx_events": errored_rx,
            "effective_phy_launch_power_w": _float(
                sim.get("phy_launch_power", math.nan)),
            "tx_electrical_power_w": _float(
                sim.get("electrical_tx_power_w", math.nan)),
            "powered_s": powered,
            "traffic_s": traffic_s,
            "edge_pdr_mean": (sum(finite_edges) / len(finite_edges)
                              if finite_edges else math.nan),
            "edge_pdr_min": min(finite_edges) if finite_edges else math.nan,
            "run_dir": str(run_dir.relative_to(SAMPLE_ROOT)),
            "failed": False,
            "error": "",
            **energy,
        }
        row["modems"] = energy["modems"]
        return row
    except Exception as exc:  # a failed run must not abort a whole sweep
        return {
            **case,
            "modems": (2 if case["technology"] == "acoustic"
                       else 2 * case["n_hops"]),
            "pdr": math.nan,
            "goodput_bps": math.nan,
            "delay_mean_s": math.nan,
            "delay_p95_s": math.nan,
            "energy_per_bit_j": math.nan,
            "energy_per_bit_uj": math.nan,
            "run_dir": str(run_dir.relative_to(SAMPLE_ROOT)),
            "failed": True,
            "error": str(exc),
        }


def run_cases(cases: list[dict], out_dir: Path, name: str,
              workers: int = 8) -> pd.DataFrame:
    out_dir.mkdir(parents=True, exist_ok=True)
    raw_root = out_dir / "runs"
    rows = [None] * len(cases)
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        futures = {
            pool.submit(run_case, case, raw_root): index
            for index, case in enumerate(cases)
        }
        for future in concurrent.futures.as_completed(futures):
            index = futures[future]
            rows[index] = future.result()
    frame = pd.DataFrame([row for row in rows if row is not None])
    frame.to_csv(out_dir / f"{name}_runs.csv", index=False)
    failed = int(frame["failed"].sum()) if "failed" in frame else 0
    print(f"{out_dir.name}/{name}: {len(frame)} runs, {failed} failed")
    return frame


def summarize(runs: pd.DataFrame, group_cols: list[str]) -> pd.DataFrame:
    good = runs[~runs["failed"]].copy()
    rows = []
    if good.empty:
        return pd.DataFrame()
    for keys, group in good.groupby(group_cols, dropna=False):
        if not isinstance(keys, tuple):
            keys = (keys,)
        row = dict(zip(group_cols, keys))
        row["runs"] = len(group)
        for metric in ("pdr", "goodput_bps", "delay_mean_s", "delay_p95_s",
                       "energy_per_bit_j", "energy_per_bit_uj"):
            row[f"{metric}_mean"] = group[metric].mean()
            row[f"{metric}_ci95"] = ci95(group[metric])
        row["n_hops"] = int(group["n_hops"].iloc[0])
        row["relay_boxes"] = int(group["relay_boxes"].iloc[0])
        row["modems"] = int(group["modems"].iloc[0])
        row["idle_floor_w"] = float(group["idle_floor_w"].iloc[0])
        rows.append(row)
    return pd.DataFrame(rows)
