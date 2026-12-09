#!/usr/bin/env python3
"""Validate the final report campaign, calibration and report-facing figures."""

from __future__ import annotations

import math
import sys
from pathlib import Path

import pandas as pd

import core
import design
import headline
import report_figures

RUN_FILES = (
    "calibration_effective/calibration_runs.csv",
    "headline_load/headline_load_runs.csv",
    "headline_packet/headline_packet_runs.csv",
)
FIGURES = (
    "fig_topology_acoustic.png",
    "fig_topology_optical.png",
    "fig_load_goodput.png",
    "fig_load_pdr.png",
    "fig_load_latency.png",
    "fig_load_energy.png",
    "fig_energy_breakdown.png",
    "fig_packet_mean.png",
    "fig_packet_p95.png",
    "fig_deploy_modems.png",
    "fig_deploy_hop.png",
)


def fail(message: str) -> None:
    print(f"FAIL: {message}")
    sys.exit(1)


def main() -> None:
    for name in RUN_FILES:
        relative = name
        path = core.DATA / relative
        if not path.is_file():
            fail(f"missing {path.relative_to(core.SAMPLE_ROOT)}")
        frame = pd.read_csv(path)
        if frame.empty:
            fail(f"empty {path.relative_to(core.SAMPLE_ROOT)}")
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
        optical_rows = frame[frame.technology == "optical"]
        if not optical_rows.empty:
            if "phy_launch_power_w" not in frame or "tx_electrical_w" not in frame:
                fail(f"{path.name}: optical PHY and electrical powers not recorded")
            if not optical_rows.phy_launch_power_w.eq(
                    design.OPTICAL["phy_launch_power_w"]).all():
                fail(f"{path.name}: effective optical PHY power mismatch")
            if not optical_rows.tx_electrical_w.eq(
                    design.OPTICAL["tx_electrical_w"]).all():
                fail(f"{path.name}: optical electrical TX power mismatch")
            # The v5 study's defining property: every optical run uses the
            # CSMA/ALOHA MAC in ACK mode, every acoustic run uses it in
            # NO-ACK mode, and no acoustic-scale timing ever leaks in.
            if not optical_rows.mac.eq("csma_aloha").all():
                fail(f"{path.name}: optical runs do not all use CSMA/ALOHA")
            if not optical_rows.ack_mode.eq(
                    design.OPTICAL["ack_mode"]).all():
                fail(f"{path.name}: optical runs do not all use the "
                     "configured ACK mode")
            listen = optical_rows.listen_time_s
            if (listen <= 0).any() or (listen >= 0.01).any():
                fail(f"{path.name}: optical listen window outside the "
                     "optical-scale derivation")
            backoff = optical_rows.mean_backoff_s
            if backoff.notna().any() and (backoff[backoff.notna()] >= 1.0).any():
                fail(f"{path.name}: mean backoff reached acoustic scale")
        acoustic_rows = frame[frame.technology == "acoustic"]
        if not acoustic_rows.empty:
            if not acoustic_rows.mac.eq("csma_aloha_noack").all():
                fail(f"{path.name}: acoustic runs do not all use the "
                     "no-ACK CSMA/ALOHA baseline")
            if not acoustic_rows.ack_mode.eq(0).all():
                fail(f"{path.name}: acoustic baseline must be NO-ACK")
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
        path = report_figures.REPORT_FIGURES / name
        if not path.is_file() or path.stat().st_size == 0:
            fail(f"missing figure {name}")

    cal = pd.read_csv(
        core.DATA / "calibration_effective" / "calibration.csv")
    for _, row in cal.iterrows():
        if abs(float(row.dmax_simulated_m) - float(row.dmax_used_m)) > 1.0e-9:
            fail(f"effective-power calibration mismatch for {row.water}")
    pure_sea = cal[cal.water == "pure sea"]
    if pure_sea.empty or float(pure_sea.dmax_simulated_m.iloc[0]) != 50.0:
        fail("effective optical PHY calibration must pass the 50 m pure-sea point")
    if not math.isclose(design.OPTICAL["phy_launch_power_w"], 0.8):
        fail("effective PHY link-budget parameter differs from calibrated value")
    if not math.isclose(design.OPTICAL["tx_electrical_w"], 17.0):
        fail("electrical transmit draw differs from the documented assumption")

    load_summary = pd.read_csv(
        core.DATA / "headline_load" / "headline_load_summary.csv")
    if set(load_summary.offered_bps) != set(headline.LOAD_RATES_BPS):
        fail("headline load grid does not match the planned rates")
    if (load_summary.runs != headline.LOAD_REPS).any():
        fail("headline load summary does not use 10 seeds per cell")
    if not load_summary.pdr.between(0.0, 1.0).all():
        fail("headline load PDR out of range")
    if load_summary.delay_p95_s_pooled.isna().any():
        fail("headline load summary has missing pooled p95 delays")
    if (load_summary.delay_samples < 100).any():
        fail("headline load summary has too few pooled delay samples")
    low = load_summary[load_summary.offered_bps == 200.0]
    if (low.sent_packets < 900).any():
        fail("headline 200 bit/s cells have fewer than 900 packets")

    thresholds = pd.read_csv(
        core.DATA / "headline_load" / "load_thresholds.csv")
    service = thresholds[thresholds.technology.isin(("acoustic", "optical"))]
    if service.r_pdr95_bps.isna().any():
        fail("one technology never reaches PDR >= 0.95 in the load grid")
    optical_r = float(
        service.loc[service.technology == "optical", "r_pdr95_bps"].iloc[0])
    acoustic_r = float(
        service.loc[service.technology == "acoustic", "r_pdr95_bps"].iloc[0])
    # The study's reason to exist: the CSMA/ALOHA chain must serve
    # comfortably above the old one-packet-per-slot TDMA pipeline bound
    # (64 kbit/s at this geometry), and the simplified no-ACK acoustic
    # baseline must beat the old TDMA frame cap (~640 bit/s there).
    if optical_r < 100000.0:
        fail("optical CSMA/ALOHA service ceiling below 100 kbit/s "
             "(the old TDMA pipeline bound was ~64 kbit/s)")
    if acoustic_r < 1000.0:
        fail("acoustic no-ACK baseline below 1 kbit/s "
             "(the old TDMA frame cap was ~640 bit/s)")
    crossover = thresholds.loc[
        thresholds.technology == "energy_crossover", "energy_crossover_bps"]
    if crossover.empty or not math.isfinite(float(crossover.iloc[0])):
        fail("no energy crossover found inside the tested load grid")

    packet_summary = pd.read_csv(
        core.DATA / "headline_packet" / "headline_packet_summary.csv")
    if set(packet_summary.packet_bytes) != set(headline.PACKET_SIZES_B):
        fail("headline packet grid does not match the planned sizes")
    if (packet_summary.runs != headline.PACKET_REPS).any():
        fail("headline packet summary does not use 5 seeds per cell")
    if (packet_summary.delay_samples < 200).any():
        fail("headline packet summary has too few pooled delay samples")

    deployment = pd.read_csv(core.DATA / "deployment" / "deployment.csv")
    for water in design.WATER:
        block = deployment[deployment.water == water["name"]]
        if block.empty:
            fail(f"missing deployment row for {water['name']}")
        n_hops, hop_m = design.optical_plan(water, headline.REPORT_DISTANCE_M)
        if (int(block.n_hops.iloc[0]) != n_hops
                or abs(float(block.hop_m.iloc[0]) - hop_m) > 1.0e-9
                or int(block.modems.iloc[0]) != 2 * n_hops):
            fail(f"deployment plan mismatch for {water['name']}")

    print("PASS: runs, MAC modes and optical-scale timings, hardware "
          "counts, energy, latency tails, single-link calibration, "
          "headline campaign and service ceilings, deployment "
          "feasibility, figures and files are consistent")


if __name__ == "__main__":
    main()
