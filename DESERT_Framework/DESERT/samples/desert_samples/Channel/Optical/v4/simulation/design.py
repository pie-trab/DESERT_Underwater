#!/usr/bin/env python3
"""Hardware and water-profile constants for the v4 1D always-on study."""

from __future__ import annotations

import math

# One-hop optical reach measured with the v4 scenario (10 Mbit/s, 17 W,
# 15 dB acquisition threshold, 125 B packets, PDR >= 0.95).  d_work is a
# conservative 80 % working hop, capped at the 50 m LUMA X-UV datasheet
# maximum.  The calibration CSV records the sweep behind these numbers.
WATER = (
    {"name": "pure sea", "c": 0.05, "dmax_m": 75.0, "d_work_m": 50.0},
    {"name": "clear ocean", "c": 0.10, "dmax_m": 50.0, "d_work_m": 40.0},
    {"name": "coastal", "c": 0.32, "dmax_m": 22.0, "d_work_m": 17.0},
    {"name": "turbid harbor", "c": 1.64, "dmax_m": 6.0, "d_work_m": 4.0},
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
    "tx_power_w": 17.0,
    "rx_power_w": 2.0,
    "rx_area_m2": 330.06e-6,
    "tx_area_m2": 36.0e-6,
}

MAX_HOPS = 50
DISTANCES_M = (25.0, 50.0, 100.0, 200.0, 500.0, 1000.0)
PACKET_SIZES_B = (64, 125, 256, 512, 1024)


def optical_plan(water: dict, distance_m: float,
                 max_hops: int = MAX_HOPS) -> tuple[int, float] | None:
    """Return (N, hop_length_m) or None when the chain exceeds max_hops."""
    hop = water["d_work_m"]
    if distance_m / hop > max_hops:
        hop = distance_m / max_hops
    if hop > water["dmax_m"] + 1.0e-9:
        return None
    n_hops = max(1, math.ceil(distance_m / hop))
    hop = distance_m / n_hops
    return n_hops, hop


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
