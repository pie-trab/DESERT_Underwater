#!/usr/bin/env python3
"""Scenario builders for the exploratory simulation sweeps."""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
import pandas as pd

import core
import design

SWEEP1_DISTANCES = design.DISTANCES_M
SWEEP1_STOP_S = 60.0
SWEEP1_PERIOD_S = 5.0
SWEEP1_REPS = 2

SWEEP2_DISTANCE_M = 500.0
SWEEP2_STOP_S = 20.0
# The load grid extends two decades above the earlier TDMA generations:
# the one-packet-per-slot TDMA pipeline saturated near 64 kbit/s, while
# the CSMA/ALOHA chain serves hundreds of kbit/s, so the grid now has to
# bracket the new saturation knee (measured near 1 Mbit/s offered).
SWEEP2_RATES_BPS = (
    100.0, 250.0, 500.0, 1000.0, 2000.0, 5000.0,
    10000.0, 20000.0, 50000.0, 100000.0, 200000.0, 500000.0,
    1000000.0, 2000000.0, 5000000.0,
)
SWEEP2_REPS = 2

SWEEP3_DISTANCE_M = 1000.0
SWEEP3_NS = (20, 25, 30, 40, 50)
SWEEP3_STOP_S = 30.0
SWEEP3_REPS = 1

SWEEP4_DISTANCES = (100.0, 500.0, 1000.0)
SWEEP4_PACKETS = design.PACKET_SIZES_B
SWEEP4_STOP_S = 45.0
SWEEP4_PERIOD_S = 10.0
SWEEP4_REPS = 2

# The 1D TCL scenarios give each physical node the IP address `node_id + 1`
# as a single octet, so no chain can express more than 254 water hops.  This
# is a scenario construction limit, not a deployment policy: the planner in
# design.optical_plan is uncapped, and cells beyond this limit are reported
# in the feasibility table instead of being simulated.
SCENARIO_MAX_HOPS = 254


def _case(sweep: str, technology: str, distance_m: float, n_hops: int,
          hop_m: float, packet_bytes: int, period_s: float, stop_s: float,
          seed: int, water: str, c: float) -> dict:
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
    return case


def _acoustic(sweep: str, distance_m: float, packet_bytes: int,
              period_s: float, stop_s: float, seed: int) -> dict:
    return _case(sweep, "acoustic", distance_m, 1, distance_m,
                 packet_bytes, period_s, stop_s, seed, "acoustic", math.nan)


def _optical(sweep: str, distance_m: float, n_hops: int, hop_m: float,
             water: dict, packet_bytes: int, period_s: float,
             stop_s: float, seed: int) -> dict:
    return _case(sweep, "optical", distance_m, n_hops, hop_m,
                 packet_bytes, period_s, stop_s, seed,
                 water["name"], water["c"])


def sweep1(reps: int = SWEEP1_REPS) -> None:
    out = core.DATA / "sweep1"
    cases = []
    for distance in SWEEP1_DISTANCES:
        for seed in range(1, reps + 1):
            cases.append(_acoustic("sweep1", distance, 125,
                                   SWEEP1_PERIOD_S, SWEEP1_STOP_S, seed))
        for water in design.WATER:
            n_hops, hop = design.optical_plan(water, distance)
            if n_hops > SCENARIO_MAX_HOPS:
                continue
            for seed in range(1, reps + 1):
                cases.append(_optical("sweep1", distance, n_hops, hop, water,
                                      125, SWEEP1_PERIOD_S, SWEEP1_STOP_S,
                                      seed))
    runs = core.run_cases(cases, out, "sweep1")
    runs.to_csv(out / "sweep1_runs.csv", index=False)
    summary = core.summarize(runs, ["technology", "water", "distance_m"])
    summary.to_csv(out / "sweep1_summary.csv", index=False)

    feasibility = []
    for water in design.WATER:
        for distance in SWEEP1_DISTANCES:
            n_hops, hop = design.optical_plan(water, distance)
            runnable = n_hops <= SCENARIO_MAX_HOPS
            feasibility.append({
                "water": water["name"], "c": water["c"],
                "distance_m": distance, "n_hops": n_hops,
                "hop_m": hop, "modems": 2 * n_hops,
                "feasible": runnable,
                "reason": ("" if runnable else
                           "scenario IP limit: N > 254 not expressible"),
            })
    pd.DataFrame(feasibility).to_csv(
        out / "sweep1_feasibility.csv", index=False)


def sweep2(reps: int = SWEEP2_REPS) -> None:
    out = core.DATA / "sweep2"
    water = design.WATER_BY_NAME["pure sea"]
    n_hops, hop = design.optical_plan(water, SWEEP2_DISTANCE_M)
    cases = []
    for rate in SWEEP2_RATES_BPS:
        period = design.offered_period(125, rate)
        for seed in range(1, reps + 1):
            cases.append(_acoustic("sweep2", SWEEP2_DISTANCE_M, 125, period,
                                   SWEEP2_STOP_S, seed))
            cases.append(_optical("sweep2", SWEEP2_DISTANCE_M, n_hops, hop,
                                  water, 125, period, SWEEP2_STOP_S, seed))
    runs = core.run_cases(cases, out, "sweep2")
    summary = core.summarize(runs, ["technology", "offered_bps"])
    summary.to_csv(out / "sweep2_summary.csv", index=False)


def sweep3(reps: int = SWEEP3_REPS) -> None:
    out = core.DATA / "sweep3"
    water = design.WATER_BY_NAME["pure sea"]
    cases = []
    for n_hops in SWEEP3_NS:
        hop = SWEEP3_DISTANCE_M / n_hops
        for seed in range(1, reps + 1):
            cases.append(_optical("sweep3", SWEEP3_DISTANCE_M, n_hops, hop,
                                  water, 125, 1.0, SWEEP3_STOP_S, seed))
    for seed in range(1, reps + 1):
        cases.append(_acoustic("sweep3", SWEEP3_DISTANCE_M, 125, 1.0,
                               SWEEP3_STOP_S, seed))
    runs = core.run_cases(cases, out, "sweep3")
    summary = core.summarize(runs, ["technology", "n_hops"])
    summary.to_csv(out / "sweep3_anchor.csv", index=False)

    # The stock DESERT optical propagation model has no independent angular
    # misalignment.  This panel is therefore an explicit geometric Monte
    # Carlo: a 60 degree full cone, Gaussian sway per node, and independent
    # hop failures.  It is kept separate from the DESERT anchor.
    def qfunc(x: float) -> float:
        return 0.5 * math.erfc(x / math.sqrt(2.0))

    sigma = np.linspace(0.0, 20.0, 201)
    p_hop = np.array([0.0 if s == 0 else 2.0 * qfunc(30.0 / s)
                      for s in sigma])
    rows = []
    for n_hops in range(20, 51):
        p_e2e = 1.0 - (1.0 - p_hop) ** n_hops
        for s, ph, pe in zip(sigma, p_hop, p_e2e):
            rows.append({"sigma_deg": s, "n_hops": n_hops,
                         "p_hop_out": ph, "p_e2e_out": pe})
    pd.DataFrame(rows).to_csv(out / "sweep3_sway_curves.csv", index=False)


def sweep4(reps: int = SWEEP4_REPS) -> None:
    out = core.DATA / "sweep4"
    water = design.WATER_BY_NAME["pure sea"]
    cases = []
    for distance in SWEEP4_DISTANCES:
        n_hops, hop = design.optical_plan(water, distance)
        for packet in SWEEP4_PACKETS:
            for seed in range(1, reps + 1):
                cases.append(_acoustic("sweep4", distance, packet,
                                       SWEEP4_PERIOD_S, SWEEP4_STOP_S, seed))
                cases.append(_optical("sweep4", distance, n_hops, hop, water,
                                      packet, SWEEP4_PERIOD_S,
                                      SWEEP4_STOP_S, seed))
    runs = core.run_cases(cases, out, "sweep4")
    summary = core.summarize(
        runs, ["technology", "distance_m", "packet_bytes"])
    summary.to_csv(out / "sweep4_summary.csv", index=False)


def calibrate(out_name: str = "calibration_effective") -> None:
    """Sweep simulated one-hop reach; this is not a field measurement."""
    out = core.DATA / out_name
    candidates = (1, 2, 3, 4, 5, 6, 8, 10, 12, 15, 17, 20, 22,
                  25, 30, 40, 50, 60, 75, 90, 100)
    cases = []
    for water in design.WATER:
        for hop in candidates:
            cases.append(_optical("cal", float(hop), 1, float(hop), water,
                                  125, 0.5, 10.0, 1))
    runs = core.run_cases(cases, out, "calibration")
    summary = core.summarize(runs, ["water", "distance_m"])
    summary.to_csv(out / "calibration_summary.csv", index=False)
    rows = []
    for water in design.WATER:
        block = summary[(summary.water == water["name"])
                        & (summary.pdr_mean >= 0.95)]
        dmax = float(block["distance_m"].max()) if not block.empty else 0.0
        rows.append({
            "water": water["name"], "c": water["c"],
            "dmax_simulated_m": dmax,
            "dmax_used_m": water["dmax_m"],
            "d_work_m": water["d_work_m"],
        })
    pd.DataFrame(rows).to_csv(out / "calibration.csv", index=False)
    print(pd.DataFrame(rows).to_string(index=False))


def calibrate_effective_power() -> None:
    """Write a fresh effective-power calibration without touching legacy runs."""
    calibrate()


def all_sweeps() -> None:
    calibrate_effective_power()
    sweep1()
    sweep2()
    sweep3()
    sweep4()
