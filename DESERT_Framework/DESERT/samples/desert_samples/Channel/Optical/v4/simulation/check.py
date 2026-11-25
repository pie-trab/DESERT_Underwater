#!/usr/bin/env python3
"""Validate the v4 dataset and figures."""

from __future__ import annotations

import math
import sys
from pathlib import Path

import pandas as pd

import core
import design

RUN_FILES = (
    "calibration/calibration_runs.csv",
    "sweep1/sweep1_runs.csv",
    "sweep2/sweep2_runs.csv",
    "sweep3/sweep3_runs.csv",
    "sweep4/sweep4_runs.csv",
)
FIGURES = (
    "01_distance_turbidity.png",
    "02_hardware_scaling.png",
    "03_load_energy.png",
    "04_sway_outage.png",
    "05_packet_size_latency.png",
    "06_single_link_loss_pdr.png",
)


def fail(message: str) -> None:
    print(f"FAIL: {message}")
    sys.exit(1)


def main() -> None:
    for relative in RUN_FILES:
        path = core.DATA / relative
        if not path.is_file():
            fail(f"missing {path.relative_to(core.V4)}")
        frame = pd.read_csv(path)
        if frame.empty:
            fail(f"empty {path.relative_to(core.V4)}")
        if int(frame["failed"].sum()) != 0:
            fail(f"{path.name} contains failed runs")
        if not frame["pdr"].between(0.0, 1.0).all():
            fail(f"{path.name}: PDR out of range")
        good = frame[frame.received_packets > 0]
        if (good.energy_total_j <= 0).any():
            fail(f"{path.name}: non-positive energy")
        if (good.energy_per_bit_j <= 0).any():
            fail(f"{path.name}: non-positive energy per bit")
        if (good.delay_p95_s <= 0).any():
            fail(f"{path.name}: non-positive p95 delay")
        for _, row in frame.iterrows():
            expected_modems = (2 if row.technology == "acoustic"
                               else 2 * int(row.n_hops))
            if int(row.modems) != expected_modems:
                fail(f"{path.name}: modem count {row.modems} != "
                     f"{expected_modems}")
            expected_hops = max(1, math.ceil(row.distance_m / row.hop_m
                                             - 1.0e-9))
            if int(row.n_hops) != expected_hops:
                fail(f"{path.name}: N {row.n_hops} != {expected_hops}")
            if int(row.relay_boxes) != int(row.n_hops) - 1:
                fail(f"{path.name}: relay-box count mismatch")

    for name in FIGURES:
        path = core.FIGURES / name
        if not path.is_file() or path.stat().st_size == 0:
            fail(f"missing figure {name}")

    cal = pd.read_csv(core.DATA / "calibration" / "calibration.csv")
    for _, row in cal.iterrows():
        if abs(float(row.dmax_measured_m) - float(row.dmax_used_m)) > 1.0e-9:
            fail(f"calibration mismatch for {row.water}")

    sweep3 = pd.read_csv(core.DATA / "sweep3" / "sweep3_anchor.csv")
    optical = sweep3[sweep3.technology == "optical"]
    if (optical.pdr_mean < 0.999).any():
        fail("sweep3 optical anchor is not lossless at sigma = 0")

    single = pd.read_csv(core.DATA / "single_link_summary.csv")
    if (single.d_work_m > single.dmax_used_m).any():
        fail("single-link summary: d_work exceeds d_max")
    if not single.loss_at_dmax_db.between(60.0, 100.0).all():
        fail("single-link summary: unexpected loss at d_max")
    if not single.pdr_at_dmax.between(0.95, 1.0).all():
        fail("single-link summary: d_max is not lossless")

    print("PASS: runs, hardware counts, energy, latency tails, "
          "single-link calibration, figures and files are consistent")


if __name__ == "__main__":
    main()
