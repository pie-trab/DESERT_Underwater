#!/usr/bin/env python3
"""Run one parameter set from presets.yaml as a single simulation.

presets.yaml is plain YAML so a configuration can be read and changed
without looking at any Python.  This module validates one preset and turns
it into the case description core.run_case() already understands.
"""

from __future__ import annotations

import math
import re
from pathlib import Path

import pandas as pd

import core
import design
import sweeps

PRESETS = Path(__file__).resolve().parent / "presets.yaml"
OUT_ROOT = core.DATA / "quick"

TECHNOLOGIES = ("acoustic", "optical")
REQUIRED = ("technology", "distance_m", "packet_bytes", "period_s",
            "stop_s", "seed")
OPTICAL_ONLY = ("water", "n_hops", "c", "phy_launch_power_w",
                "ack_mode", "listen_time_s", "ack_timeout_s",
                "wait_costant_s", "backoff_tuner", "max_tx_tries")
OPTIONAL = ("note", *OPTICAL_ONLY, "depth_m")

# Both TCL scenarios start the traffic at 0.1 s; this is not a preset key.
TRAFFIC_START_S = 0.1

# A preset name becomes a directory name and a command-line argument.
NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")


class QuickError(Exception):
    """A configuration problem; the message is the full explanation."""


def _unique_key_loader():
    """Return a SafeLoader subclass that rejects a repeated mapping key."""
    import yaml

    class UniqueKeyLoader(yaml.SafeLoader):
        def construct_mapping(self, node, deep=False):
            # Inspect the mapping before PyYAML resolves `<<` merge keys, so
            # a merged base may be overridden but a literal repeat is an
            # error instead of a silently ignored value.
            keys = [self.construct_object(key, deep=deep)
                    for key, _ in node.value
                    if key.tag != "tag:yaml.org,2002:merge"]
            repeated = sorted({str(key) for key in keys
                               if keys.count(key) > 1})
            if repeated:
                raise yaml.constructor.ConstructorError(
                    "while constructing a mapping", node.start_mark,
                    f"found duplicate key(s) {', '.join(repeated)}",
                    node.start_mark)
            return super().construct_mapping(node, deep=deep)

    return UniqueKeyLoader


def load_presets() -> dict:
    """Read presets.yaml, preserving the order of the file."""
    try:
        import yaml
    except ImportError as exc:
        raise QuickError(
            "PyYAML is required by `run.py quick` but is not installed in "
            "this Python environment.  Install it (for example "
            "`pip install pyyaml`) and try again.") from exc
    if not PRESETS.is_file():
        raise QuickError(f"missing preset file {PRESETS}")
    try:
        with PRESETS.open(encoding="utf-8") as handle:
            presets = yaml.load(handle, Loader=_unique_key_loader())
    except yaml.YAMLError as exc:
        raise QuickError(
            f"{PRESETS.name} is not valid YAML:\n{exc}") from exc
    if not isinstance(presets, dict):
        raise QuickError(
            f"{PRESETS.name} must contain one `<name>:` mapping per preset")
    for name, params in presets.items():
        if not isinstance(name, str) or not NAME_RE.fullmatch(name):
            raise QuickError(
                f"invalid preset name {name!r} in {PRESETS.name}: use "
                "letters, digits, '-', '_' and '.'")
        if not isinstance(params, dict):
            raise QuickError(
                f"preset {name!r} in {PRESETS.name} must be a mapping from "
                "parameter names to values")
    return presets


def parse_overrides(items: list[str]) -> dict:
    """Turn `key=value` command-line arguments into preset values."""
    overrides = {}
    for item in items:
        key, separator, text = item.partition("=")
        key = key.strip()
        if not separator or not key:
            raise QuickError(
                f"override {item!r} must be written as key=value")
        overrides[key] = _scalar(text.strip())
    return overrides


def _scalar(text: str):
    """Read an override as an int, a float or a string, in that order."""
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "'\"":
        return text[1:-1]
    for convert in (int, float):
        try:
            return convert(text)
        except ValueError:
            continue
    return text


def resolve(name: str, params: dict) -> dict:
    """Turn one preset into the case description core.run_case() expects."""
    unknown = sorted(set(params) - set(REQUIRED) - set(OPTIONAL))
    if unknown:
        raise QuickError(
            f"preset {name!r}: unknown key(s) {', '.join(unknown)}; allowed "
            f"keys are {', '.join(REQUIRED)} and, optionally, "
            f"{', '.join(OPTIONAL)}")
    missing = [key for key in REQUIRED if key not in params]
    if missing:
        raise QuickError(
            f"preset {name!r}: missing key(s) {', '.join(missing)}")

    technology = params["technology"]
    if technology not in TECHNOLOGIES:
        raise QuickError(
            f"preset {name!r}: technology must be one of "
            f"{' or '.join(TECHNOLOGIES)}, got {technology!r}")

    distance = _positive("distance_m", params)
    packet = _whole("packet_bytes", params, minimum=1)
    period = _positive("period_s", params)
    stop = _positive("stop_s", params)
    if stop <= TRAFFIC_START_S:
        raise QuickError(
            f"preset {name!r}: stop_s must be later than the "
            f"{TRAFFIC_START_S:g} s traffic start, got {stop:g}")
    case = {
        "sweep": "quick",
        "technology": technology,
        "distance_m": distance,
        "packet_bytes": packet,
        "cbr_period_s": period,
        "stop_s": stop,
        "start_s": TRAFFIC_START_S,
        "seed": _whole("seed", params, minimum=1),
        "depth_m": _number("depth_m", params.get("depth_m", -10.0)),
    }

    if technology == "acoustic":
        irrelevant = [key for key in OPTICAL_ONLY if key in params]
        if irrelevant:
            raise QuickError(
                f"preset {name!r}: {', '.join(irrelevant)} can only be used "
                "with optical presets")
        case.update(n_hops=1, hop_m=distance, water="acoustic",
                    c=math.nan, phy_launch_power_w=math.nan,
                    tx_electrical_w=design.ACOUSTIC["tx_power_w"])
        return case

    water_name = params.get("water")
    if (not isinstance(water_name, str)
            or water_name not in design.WATER_BY_NAME):
        found = ("but it is not set" if water_name is None
                 else f"got {water_name!r}")
        raise QuickError(
            f"preset {name!r}: optical presets need `water` set to one of "
            f"{', '.join(design.WATER_BY_NAME)}, {found}")
    water = design.WATER_BY_NAME[water_name]
    if "n_hops" in params:
        n_hops = _whole("n_hops", params, minimum=1)
    else:
        n_hops, _ = design.optical_plan(water, distance)
    if n_hops > sweeps.SCENARIO_MAX_HOPS:
        raise QuickError(
            f"preset {name!r}: {n_hops} hops exceed the "
            f"{sweeps.SCENARIO_MAX_HOPS}-hop limit of the 1D scenario; "
            "shorten distance_m or set n_hops")
    case.update(
        n_hops=n_hops, hop_m=distance / n_hops, water=water["name"],
        c=_non_negative("c", params.get("c", water["c"])),
        phy_launch_power_w=_non_negative(
            "phy_launch_power_w",
            params.get("phy_launch_power_w",
                       design.OPTICAL["phy_launch_power_w"])),
        tx_electrical_w=design.OPTICAL["tx_electrical_w"],
        ack_mode=_whole("ack_mode",
                        {"ack_mode": params.get(
                            "ack_mode", design.OPTICAL["ack_mode"])},
                        minimum=0),
    )
    if case["ack_mode"] not in (0, 1):
        raise QuickError(
            f"preset {name!r}: ack_mode must be 0 (pure ALOHA) or 1 "
            f"(CSMA with ACK and backoff), got {case['ack_mode']}")
    # Optional explicit CSMA timings.  A missing key keeps the scenario's
    # own derivation from airtime and propagation delay; an explicit
    # value overrides it for this run only.
    if "listen_time_s" in params:
        case["listen_time_s"] = _non_negative(
            "listen_time_s", params["listen_time_s"])
    if "ack_timeout_s" in params:
        case["ack_timeout_s"] = _non_negative(
            "ack_timeout_s", params["ack_timeout_s"])
    if "wait_costant_s" in params:
        case["wait_costant_s"] = _non_negative(
            "wait_costant_s", params["wait_costant_s"])
    if "backoff_tuner" in params:
        case["backoff_tuner"] = _non_negative(
            "backoff_tuner", params["backoff_tuner"])
    if "max_tx_tries" in params:
        case["max_tx_tries"] = _whole(
            "max_tx_tries", params, minimum=1)
    return case


def _number(key: str, value) -> float:
    """Return value as a finite float, or explain why it is not one."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise QuickError(f"{key} must be a number, got {value!r}")
    number = float(value)
    if not math.isfinite(number):
        raise QuickError(f"{key} must be a finite number, got {value!r}")
    return number


def _whole(key: str, params: dict, minimum: int) -> int:
    number = _number(key, params[key])
    if number != int(number) or number < minimum:
        raise QuickError(
            f"{key} must be a whole number >= {minimum}, "
            f"got {params[key]!r}")
    return int(number)


def _positive(key: str, params: dict) -> float:
    number = _number(key, params[key])
    if number <= 0.0:
        raise QuickError(
            f"{key} must be greater than zero, got {params[key]!r}")
    return number


def _non_negative(key: str, value) -> float:
    number = _number(key, value)
    if number < 0.0:
        raise QuickError(f"{key} must not be negative, got {value!r}")
    return number


def run_quick(name: str, overrides: list[str]) -> pd.DataFrame:
    """Run one preset, with optional key=value overrides, and report it."""
    presets = load_presets()
    if name not in presets:
        raise QuickError(
            f"unknown preset {name!r}; available: {', '.join(presets)}")
    params = {**presets[name], **parse_overrides(overrides)}
    case = resolve(name, params)
    out_dir = OUT_ROOT / name
    print(_describe(name, case), flush=True)
    runs = core.run_cases([case], out_dir, "quick")
    print(_format_runs(runs))
    print(f"saved to {out_dir.relative_to(core.SAMPLE_ROOT)}/ "
          "(quick_runs.csv and runs/<case>/ns.out)")
    return runs


def list_presets() -> None:
    """Print every preset with a one-line summary of its configuration."""
    presets = load_presets()
    print(f"{PRESETS.name}: {len(presets)} presets\n")
    for name, params in presets.items():
        water = f", {params['water']}" if "water" in params else ""
        print(f"  {name:<22} {params.get('technology', '?')}, "
              f"D = {params.get('distance_m', '?')} m{water}")
        note = params.get("note")
        if note:
            print(f"  {'':<22} {note}")
    print("\nrun one with: python3 simulation/run.py quick <name> "
          "[key=value ...]")


def _describe(name: str, case: dict) -> str:
    """Explain the resolved simulation before it runs."""
    offered = case["packet_bytes"] * 8.0 / case["cbr_period_s"]
    lines = [f"preset {name}"]
    if case["technology"] == "acoustic":
        lines.append(
            f"  acoustic: D = {case['distance_m']:g} m, one direct hop, "
            f"2 modems, depth {case['depth_m']:g} m")
    else:
        lines.append(
            f"  optical: D = {case['distance_m']:g} m, {case['water']} "
            f"(c = {case['c']:g} 1/m), N = {case['n_hops']} hops of "
            f"{case['hop_m']:.4g} m, {2 * case['n_hops']} modems")
        lines.append(
            f"  optical MAC: CSMA/ALOHA, ack_mode = {case['ack_mode']} "
            f"({'ACK + backoff' if case['ack_mode'] else 'pure ALOHA'}), "
            + ("timings derived from airtime and hop propagation"
               if "listen_time_s" not in case
               else f"listen_time_s = {case['listen_time_s']:g} s (explicit)")
            + f", depth {case['depth_m']:g} m")
    lines.append(
        f"  traffic: {case['packet_bytes']} B every "
        f"{case['cbr_period_s']:g} s ({offered:.4g} bit/s offered), stop "
        f"at {case['stop_s']:g} s, seed {case['seed']}")
    return "\n".join(lines)


def _value(value, unit: str = "") -> str:
    """Format one metric; a value with no delivered packets is shown n/a."""
    try:
        number = float(value)
    except (TypeError, ValueError):
        number = math.nan
    if not math.isfinite(number):
        return "n/a"
    return f"{number:.4g}{unit}"


def _format_runs(runs: pd.DataFrame) -> str:
    blocks = []
    for _, row in runs.iterrows():
        if row["failed"]:
            log = core.SAMPLE_ROOT / str(row["run_dir"]) / "ns.out"
            blocks.append(f"FAILED: {row['error']}\n  ns output: {log}")
            continue
        offered = row["packet_bytes"] * 8.0 / row["cbr_period_s"]
        blocks.append("\n".join([
            "results",
            f"  hops / modems          "
            f"{int(row['n_hops'])} / {int(row['modems'])}",
            f"  sent / received        "
            f"{int(row['sent_packets'])} / {int(row['received_packets'])}",
            f"  PDR                    {_value(row['pdr'])}",
            f"  goodput                {_value(row['goodput_bps'])} bit/s"
            f"  (offered {_value(offered)} bit/s)",
            f"  mean delay             {_value(row['delay_mean_s'])} s",
            f"  p95 delay              {_value(row['delay_p95_s'])} s",
            f"  worst single-hop PDR   {_value(row['edge_pdr_min'])}",
            f"  energy per bit         "
            f"{_value(row['energy_per_bit_j'] * 1e3)} mJ/bit",
        ]))
    return "\n".join(blocks)
