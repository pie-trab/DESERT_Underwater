#!/usr/bin/env python3
"""Fixed-500 m headline campaign for the final report.

The report is centred on one deployment question: at a 500 m source--sink
distance, when does the uncapped pure-sea optical relay chain justify its
always-on modem cost compared with a two-modem direct acoustic link?

The load campaign uses more seeds and longer low-load runs than the older
sweep2, so the PDR and p95-delay statements are based on a useful number of
packets instead of a handful of Poisson arrivals.
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
import pandas as pd

import core
import design

# The fixed-500 m report campaign.  The offered-load grid keeps every
# point of the TDMA generation and extends it above the old 64 kbit/s
# TDMA pipeline bound, because the CSMA/ALOHA optical chain serves
# hundreds of kbit/s and saturates near 1 Mbit/s offered (measured with
# the derived listen/backoff timings; see docs/METHOD.md).
LOAD_RATES_BPS = (
    200.0, 500.0, 1000.0, 2000.0, 5000.0, 8000.0,
    10000.0, 15000.0, 20000.0, 30000.0, 50000.0,
    100000.0, 200000.0, 500000.0, 800000.0, 1000000.0,
    2000000.0, 5000000.0,
)
LOAD_REPS = 10
TARGET_PACKETS_PER_RUN = 100
MIN_STOP_S = 20.0

PACKET_SIZES_B = design.PACKET_SIZES_B
PACKET_PERIOD_S = 10.0
PACKET_STOP_S = 600.0
PACKET_REPS = 5

REPORT_DISTANCE_M = 500.0


def _case(sweep: str, technology: str, distance_m: float, n_hops: int,
          hop_m: float, packet_bytes: int, period_s: float, stop_s: float,
          seed: int, water: str, c: float) -> dict:
    """Build one run description accepted by core.run_case()."""
    case = {
        "sweep": sweep,
        "technology": technology,
        "distance_m": distance_m,
        "n_hops": n_hops,
        "hop_m": hop_m,
        "packet_bytes": packet_bytes,
        "cbr_period_s": period_s,
        "stop_s": stop_s,
        "start_s": 0.1,
        "seed": seed,
        "water": water,
        "c": c,
    }
    if technology == "optical":
        case["phy_launch_power_w"] = design.OPTICAL["phy_launch_power_w"]
        case["tx_electrical_w"] = design.OPTICAL["tx_electrical_w"]
        case["ack_mode"] = design.OPTICAL["ack_mode"]
    else:
        case["phy_launch_power_w"] = math.nan
        case["tx_electrical_w"] = design.ACOUSTIC["tx_power_w"]
    return case


def _acoustic_case(sweep: str, distance_m: float, packet_bytes: int,
                   period_s: float, stop_s: float, seed: int) -> dict:
    return _case(sweep, "acoustic", distance_m, 1, distance_m,
                 packet_bytes, period_s, stop_s, seed, "acoustic", math.nan)


def _optical_case(sweep: str, distance_m: float, n_hops: int, hop_m: float,
                  water: dict, packet_bytes: int, period_s: float,
                  stop_s: float, seed: int) -> dict:
    case = _case(sweep, "optical", distance_m, n_hops, hop_m,
                 packet_bytes, period_s, stop_s, seed,
                 water["name"], water["c"])
    case["phy_launch_power_w"] = design.OPTICAL["phy_launch_power_w"]
    case["tx_electrical_w"] = design.OPTICAL["tx_electrical_w"]
    return case


def _headline_plan() -> tuple[dict, int, float]:
    water = design.WATER_BY_NAME["pure sea"]
    n_hops, hop_m = design.optical_plan(water, REPORT_DISTANCE_M)
    return water, n_hops, hop_m


def load_cases(reps: int = LOAD_REPS) -> list[dict]:
    """Build the fixed-500 m offered-load campaign.

    Low-rate runs are made long enough to send about 100 packets per seed.
    High-rate runs stay at the 20 s minimum; the CBR counters remain well
    below their 16-bit limit.
    """
    water, n_hops, hop_m = _headline_plan()
    cases: list[dict] = []
    for rate in LOAD_RATES_BPS:
        packet = 125
        period = design.offered_period(packet, rate)
        stop = max(MIN_STOP_S, TARGET_PACKETS_PER_RUN * period)
        for seed in range(1, reps + 1):
            cases.append(_acoustic_case(
                "headline_load", REPORT_DISTANCE_M, packet, period, stop,
                seed))
            cases.append(_optical_case(
                "headline_load", REPORT_DISTANCE_M, n_hops, hop_m, water,
                packet, period, stop, seed))
    return cases


def packet_cases(reps: int = PACKET_REPS) -> list[dict]:
    """Build the secondary packet-size/application campaign.

    A 10 s mean period keeps the comparison at low load.  The 600 s run
    gives each seed about 60 packets, enough for a pooled p95 estimate.
    """
    water, n_hops, hop_m = _headline_plan()
    cases: list[dict] = []
    for packet in PACKET_SIZES_B:
        for seed in range(1, reps + 1):
            cases.append(_acoustic_case(
                "headline_packet", REPORT_DISTANCE_M, packet,
                PACKET_PERIOD_S, PACKET_STOP_S, seed))
            cases.append(_optical_case(
                "headline_packet", REPORT_DISTANCE_M, n_hops, hop_m, water,
                packet, PACKET_PERIOD_S, PACKET_STOP_S, seed))
    return cases


def _wilson_interval(successes: int, trials: int) -> tuple[float, float]:
    """Return the 95% Wilson interval for a binomial proportion."""
    if trials <= 0:
        return math.nan, math.nan
    z = 1.959963984540054
    p = successes / trials
    denominator = 1.0 + z * z / trials
    centre = (p + z * z / (2.0 * trials)) / denominator
    radius = (z * math.sqrt(
        p * (1.0 - p) / trials + z * z / (4.0 * trials * trials))
        / denominator)
    return max(0.0, centre - radius), min(1.0, centre + radius)


def _pooled_delays(group: pd.DataFrame) -> list[float]:
    """Read all sink traces in a group and return delivered-packet delays."""
    delays: list[float] = []
    for _, row in group.iterrows():
        trace = core.SIM_DIR.parent / str(row["run_dir"]) / "tracefile_sink.txt"
        if not trace.is_file():
            continue
        for line in trace.read_text(
                encoding="utf-8", errors="replace").splitlines():
            fields = line.split()
            if len(fields) < 2:
                continue
            now = core._float(fields[0])
            created = core._float(fields[1])
            delay = now - created
            if math.isfinite(delay) and 0.0 <= delay < 1.0e6:
                delays.append(delay)
    return delays


def aggregate_runs(runs: pd.DataFrame,
                   group_cols: list[str]) -> pd.DataFrame:
    """Aggregate runs with packet-count PDR and pooled p95 delay."""
    rows: list[dict] = []
    for keys, group in runs.groupby(group_cols, dropna=False):
        if not isinstance(keys, tuple):
            keys = (keys,)
        row = dict(zip(group_cols, keys))
        row["runs"] = len(group)

        sent = int(group["sent_packets"].sum())
        received = int(group["received_packets"].sum())
        pdr = received / sent if sent else math.nan
        lower, upper = _wilson_interval(received, sent)
        row["sent_packets"] = sent
        row["received_packets"] = received
        row["pdr"] = pdr
        row["pdr_lower95"] = lower
        row["pdr_upper95"] = upper
        row["pdr_ci95"] = (upper - lower) / 2.0
        row["pdr_seed_mean"] = float(group["pdr"].mean())
        row["pdr_seed_ci95"] = core.ci95(group["pdr"])

        for metric in ("goodput_bps", "delay_mean_s", "delay_std_s",
                       "delay_p95_s", "energy_total_j", "energy_active_j",
                       "energy_idle_j", "energy_per_bit_j",
                       "energy_per_bit_uj"):
            row[f"{metric}_mean"] = group[metric].mean()
            row[f"{metric}_ci95"] = core.ci95(group[metric])

        delays = _pooled_delays(group)
        row["delay_p95_s_pooled"] = (
            float(np.percentile(delays, 95)) if delays else math.nan)
        row["delay_samples"] = len(delays)

        delivered_bits = group["delivered_bits"]
        row["active_energy_per_bit_j"] = float(
            (group["energy_active_j"] / delivered_bits).mean())
        row["idle_energy_per_bit_j"] = float(
            (group["energy_idle_j"] / delivered_bits).mean())
        row["total_energy_per_bit_j"] = float(
            (group["energy_total_j"] / delivered_bits).mean())

        row["n_hops"] = int(group["n_hops"].iloc[0])
        row["relay_boxes"] = int(group["relay_boxes"].iloc[0])
        row["modems"] = int(group["modems"].iloc[0])
        row["idle_floor_w"] = float(group["idle_floor_w"].iloc[0])
        row["phy_launch_power_w"] = float(
            group["phy_launch_power_w"].iloc[0])
        row["tx_electrical_w"] = float(group["tx_electrical_w"].iloc[0])
        row["packet_bytes"] = int(group["packet_bytes"].iloc[0])
        if "offered_bps" in group:
            offered = float(group["offered_bps"].iloc[0])
            row["offered_bps"] = offered
            row["goodput_efficiency"] = (
                row["goodput_bps_mean"] / offered if offered > 0 else math.nan)

        rows.append(row)
    return pd.DataFrame(rows).sort_values(group_cols).reset_index(drop=True)


def _largest_passing(block: pd.DataFrame, p95_limit_s: float | None
                     ) -> float:
    """Largest tested offered load meeting aggregate PDR and optional p95."""
    mask = block["pdr"] >= 0.95
    if p95_limit_s is not None:
        mask &= block["delay_p95_s_mean"] <= p95_limit_s
    passing = block[mask]
    return float(passing["offered_bps"].max()) if not passing.empty else math.nan


def _log_crossing(x: pd.Series, y1: pd.Series, y2: pd.Series) -> float:
    """Interpolate the log-load where two positive curves cross."""
    frame = pd.DataFrame({
        "x": x, "y1": y1, "y2": y2,
    }).dropna()
    frame = frame[(frame["x"] > 0) & (frame["y1"] > 0) & (frame["y2"] > 0)]
    frame = frame.sort_values("x")
    values = frame.to_dict("split")["data"]
    for left, right in zip(values, values[1:]):
        x0, a0, b0 = left
        x1, a1, b1 = right
        d0 = math.log10(a0) - math.log10(b0)
        d1 = math.log10(a1) - math.log10(b1)
        if d0 == 0:
            return x0
        if d0 * d1 < 0:
            fraction = d0 / (d0 - d1)
            return 10.0 ** (math.log10(x0)
                            + fraction * (math.log10(x1) - math.log10(x0)))
    return math.nan


def load_thresholds(summary: pd.DataFrame) -> pd.DataFrame:
    """Derive service ceilings and the energy crossover from load results."""
    rows: list[dict] = []
    for technology, block in summary.groupby("technology"):
        block = block.sort_values("offered_bps")
        rows.append({
            "technology": technology,
            "r_pdr95_bps": _largest_passing(block, None),
            "r_pdr95_delay1s_bps": _largest_passing(block, 1.0),
            "r_pdr95_delay100ms_bps": _largest_passing(block, 0.1),
            "max_tested_goodput_bps": float(block["goodput_bps_mean"].max()),
            "energy_crossover_bps": math.nan,
            "energy_crossing_lower_load_bps": math.nan,
            "energy_crossing_upper_load_bps": math.nan,
            "acoustic_pdr_at_crossing_lower": math.nan,
            "acoustic_pdr_at_crossing_upper": math.nan,
            "modems": int(block["modems"].iloc[0]),
            "n_hops": int(block["n_hops"].iloc[0]),
        })

    acoustic = summary[summary.technology == "acoustic"].sort_values(
        "offered_bps")
    optical = summary[summary.technology == "optical"].sort_values(
        "offered_bps")
    merged = acoustic.merge(
        optical, on="offered_bps", suffixes=("_acoustic", "_optical"))
    crossing_lower = math.nan
    crossing_upper = math.nan
    acoustic_pdr_lower = math.nan
    acoustic_pdr_upper = math.nan
    records = merged.to_dict("records")
    for left, right in zip(records, records[1:]):
        d0 = (math.log10(left["total_energy_per_bit_j_acoustic"])
              - math.log10(left["total_energy_per_bit_j_optical"]))
        d1 = (math.log10(right["total_energy_per_bit_j_acoustic"])
              - math.log10(right["total_energy_per_bit_j_optical"]))
        if d0 * d1 <= 0:
            crossing_lower = float(left["offered_bps"])
            crossing_upper = float(right["offered_bps"])
            acoustic_pdr_lower = float(left["pdr_acoustic"])
            acoustic_pdr_upper = float(right["pdr_acoustic"])
            break
    crossover = _log_crossing(
        merged["offered_bps"],
        merged["total_energy_per_bit_j_acoustic"],
        merged["total_energy_per_bit_j_optical"])
    rows.append({
        "technology": "energy_crossover",
        "r_pdr95_bps": math.nan,
        "r_pdr95_delay1s_bps": math.nan,
        "r_pdr95_delay100ms_bps": math.nan,
        "max_tested_goodput_bps": math.nan,
        "energy_crossover_bps": crossover,
        "energy_crossing_lower_load_bps": crossing_lower,
        "energy_crossing_upper_load_bps": crossing_upper,
        "acoustic_pdr_at_crossing_lower": acoustic_pdr_lower,
        "acoustic_pdr_at_crossing_upper": acoustic_pdr_upper,
        "modems": math.nan,
        "n_hops": math.nan,
    })
    return pd.DataFrame(rows)


def deployment_table() -> pd.DataFrame:
    """Uncapped relay/modem plan at the fixed 500 m report distance."""
    rows: list[dict] = []
    for water in design.WATER:
        n_hops, hop_m = design.optical_plan(water, REPORT_DISTANCE_M)
        rows.append({
            "water": water["name"], "c": water["c"],
            "dmax_m": water["dmax_m"],
            "d_work_m": water["d_work_m"],
            "n_hops": n_hops, "hop_m": hop_m,
            "modems": 2 * n_hops,
        })
    return pd.DataFrame(rows).assign(
        phy_launch_power_w=design.OPTICAL["phy_launch_power_w"],
        tx_electrical_w=design.OPTICAL["tx_electrical_w"])


def run_load(reps: int = LOAD_REPS) -> pd.DataFrame:
    out = core.DATA / "headline_load"
    cases = load_cases(reps)
    runs = core.run_cases(cases, out, "headline_load")
    summary = aggregate_runs(runs, ["technology", "offered_bps"])
    summary.to_csv(out / "headline_load_summary.csv", index=False)
    thresholds = load_thresholds(summary)
    thresholds.to_csv(out / "load_thresholds.csv", index=False)
    print(thresholds.to_string(index=False))
    return summary


def run_packet(reps: int = PACKET_REPS) -> pd.DataFrame:
    out = core.DATA / "headline_packet"
    cases = packet_cases(reps)
    runs = core.run_cases(cases, out, "headline_packet")
    summary = aggregate_runs(runs, ["technology", "packet_bytes"])
    summary.to_csv(out / "headline_packet_summary.csv", index=False)
    return summary


def write_deployment() -> pd.DataFrame:
    out = core.DATA / "deployment"
    out.mkdir(parents=True, exist_ok=True)
    deployment = deployment_table()
    deployment.to_csv(out / "deployment.csv", index=False)
    return deployment


def headline() -> None:
    """Run the fixed-500 m load and packet campaigns, then export deployment."""
    run_load()
    run_packet()
    write_deployment()
