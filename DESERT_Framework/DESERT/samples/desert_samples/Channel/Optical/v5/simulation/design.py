#!/usr/bin/env python3
"""Hardware and representative water-profile constants for the 1D study."""

from __future__ import annotations

import math

# The effective optical PHY launch-power parameter is calibrated so the
# 10 Mbit/s threshold model's largest passing pure-sea test distance matches
# the LUMA X-UV 50 m range specification. It is not a published optical
# launch-power measurement. Electrical power draw is tracked separately.
WATER = (
    {"name": "pure sea", "c": 0.05, "dmax_m": 50.0, "d_work_m": 40.0},
    {"name": "clear ocean", "c": 0.10, "dmax_m": 30.0, "d_work_m": 24.0},
    {"name": "coastal", "c": 0.32, "dmax_m": 15.0, "d_work_m": 12.0},
    {"name": "turbid harbor", "c": 1.64, "dmax_m": 4.0, "d_work_m": 3.2},
)

WATER_BY_NAME = {w["name"]: w for w in WATER}

ACOUSTIC = {
    "bitrate_bps": 2500.0,
    "freq_hz": 26000.0,
    "bandwidth_hz": 16000.0,
    "tx_power_w": 20.0,
    "rx_power_w": 0.4,
    "source_level_db": 180.0,
    "spreading_k": 1.5,
}

OPTICAL = {
    "bitrate_bps": 10.0e6,
    "wavelength_nm": 395.0,
    "beam_full_deg": 60.0,
    "beam_half_deg": 30.0,
    "phy_launch_power_w": 0.8,
    "tx_electrical_w": 17.0,
    "rx_power_w": 2.0,
    "rx_area_m2": 330.06e-6,
    "tx_area_m2": 36.0e-6,
    # CSMA/ALOHA acknowledgement mode of the optical chain: 1 runs the
    # full ACK + exponential-backoff machinery whose timings the scenario
    # derives from the packet airtime and hop propagation delay; 0
    # degenerates to a listen-spaced pure ALOHA without retransmissions
    # (that mode schedules no backoff timer at all).
    "ack_mode": 1,
}

DISTANCES_M = (25.0, 50.0, 100.0, 200.0, 500.0, 1000.0)
PACKET_SIZES_B = (64, 125, 256, 512, 1024)


def optical_plan(water: dict, distance_m: float) -> tuple[int, float]:
    """Return (N, hop_length_m) on the nominal working hop.

    The chain length is deliberately uncapped: every water class gets a
    plan, and the required relay fleet is reported as a deployment cost
    instead of a feasibility verdict.
    """
    hop = water["d_work_m"]
    n_hops = max(1, math.ceil(distance_m / hop))
    return n_hops, distance_m / n_hops


def offered_period(packet_bytes: int, offered_bps: float) -> float:
    """CBR mean inter-arrival time for a target offered rate."""
    return 8.0 * packet_bytes / offered_bps


def optical_loss_db(c: float, distance_m: float) -> float:
    """Single-hop loss of the DESERT finite-aperture optical model."""
    theta = math.radians(OPTICAL["beam_half_deg"])
    d = distance_m
    gain = (
        2.0 * OPTICAL["rx_area_m2"]
        / (math.pi * d * d * (1.0 - math.cos(theta))
           + 2.0 * OPTICAL["tx_area_m2"])
        * math.exp(-c * d)
    )
    return -10.0 * math.log10(gain)
