#!/usr/bin/env python3
"""Publication-style figures for the exploratory simulation sweeps."""

from __future__ import annotations

from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.ticker import FixedLocator, FuncFormatter
import numpy as np
import pandas as pd

import core
import design
import sweeps

plt.rcParams.update({
    "font.size": 9,
    "axes.titlesize": 10,
    "axes.labelsize": 9,
    "legend.fontsize": 8,
    "figure.dpi": 160,
    "savefig.bbox": "tight",
})

WATER_COLORS = {
    "pure sea": "#0077b6",
    "clear ocean": "#00b4d8",
    "coastal": "#e76f51",
    "turbid harbor": "#7f3b08",
}
TECH_STYLE = {
    "acoustic": {"color": "#111111", "ls": "--", "marker": "s"},
    "optical": {"color": "#0077b6", "ls": "-", "marker": "o"},
}


def _save(fig, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(path)
    plt.close(fig)
    print(f"wrote {path.relative_to(core.SAMPLE_ROOT)}")


def _distance_ticks(ax) -> None:
    ticks = [25, 50, 100, 200, 500, 1000]
    ax.xaxis.set_major_locator(FixedLocator(ticks))
    ax.xaxis.set_major_formatter(FuncFormatter(lambda x, _: f"{x:g}"))
    ax.tick_params(axis="x", labelbottom=True)


def _count_ticks(ax, ticks: list[int]) -> None:
    ax.yaxis.set_major_locator(FixedLocator(ticks))
    ax.yaxis.set_major_formatter(FuncFormatter(lambda y, _: f"{y:g}"))
    ax.tick_params(axis="y", labelleft=True)


def _water_line(ax, x, y, water, label=None, **kwargs):
    return ax.plot(x, y, color=WATER_COLORS.get(water, "#333333"),
                   marker="o", ms=3.5, lw=1.4, label=label or water,
                   **kwargs)


def plot_sweep1() -> None:
    root = core.DATA / "sweep1"
    summary = pd.read_csv(root / "sweep1_summary.csv")
    feasibility = pd.read_csv(root / "sweep1_feasibility.csv")
    acoustic = summary[summary.technology == "acoustic"]
    optical = summary[summary.technology == "optical"]

    fig, axes = plt.subplots(2, 2, figsize=(7.8, 5.9), sharex=True,
                             constrained_layout=True)
    ax = axes[0, 0]
    ax.plot(acoustic.distance_m, acoustic.pdr_mean, **TECH_STYLE["acoustic"],
            label="acoustic (1 hop)")
    for water in design.WATER:
        block = optical[optical.water == water["name"]].sort_values("distance_m")
        if not block.empty:
            _water_line(ax, block.distance_m, block.pdr_mean,
                        water["name"])
        bad = feasibility[(feasibility.water == water["name"])
                          & (~feasibility.feasible)]
        if not bad.empty:
            ax.scatter(bad.distance_m, np.full(len(bad), -0.03),
                       marker="x", s=34, color=WATER_COLORS[water["name"]],
                       clip_on=False)
    ax.text(30, 0.72, "all feasible cells: PDR = 1.0",
            fontsize=7.5, color="#444444")
    ax.text(430, 0.03, "turbid 1 km: N = 313 beyond\nscenario address space",
            fontsize=7, color="#7f3b08")
    ax.set_ylabel("PDR")
    ax.set_ylim(-0.05, 1.05)
    ax.set_title("Delivery ratio vs distance")
    ax.grid(alpha=0.3, which="both")

    ax = axes[0, 1]
    ax.plot(acoustic.distance_m, acoustic.goodput_bps_mean,
            **TECH_STYLE["acoustic"], label="acoustic (1 hop)")
    for water in design.WATER:
        block = optical[optical.water == water["name"]].sort_values("distance_m")
        if not block.empty:
            _water_line(ax, block.distance_m, block.goodput_bps_mean,
                        water["name"])
    ax.set_yscale("log")
    ax.text(30, 265, "feasible optical profiles overlap",
            fontsize=7.5, color="#444444")
    ax.set_ylabel("goodput (bit/s)")
    ax.set_title("End-to-end goodput")
    ax.grid(alpha=0.3, which="both")

    ax = axes[1, 0]
    ax.plot(acoustic.distance_m, acoustic.delay_mean_s_mean,
            **TECH_STYLE["acoustic"], label="acoustic (1 hop)")
    for water in design.WATER:
        block = optical[optical.water == water["name"]].sort_values("distance_m")
        if not block.empty:
            _water_line(ax, block.distance_m, block.delay_mean_s_mean,
                        water["name"])
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_xlabel("end-to-end distance D (m)")
    ax.set_ylabel("mean delay (s)")
    ax.set_title("Mean end-to-end latency")
    ax.grid(alpha=0.3, which="both")
    _distance_ticks(ax)

    ax = axes[1, 1]
    ax.plot(acoustic.distance_m, acoustic.energy_per_bit_j_mean * 1e3,
            **TECH_STYLE["acoustic"], label="acoustic (1 hop)")
    for water in design.WATER:
        block = optical[optical.water == water["name"]].sort_values("distance_m")
        if not block.empty:
            _water_line(ax, block.distance_m,
                        block.energy_per_bit_j_mean * 1e3, water["name"])
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_xlabel("end-to-end distance D (m)")
    ax.set_ylabel("energy per delivered bit (mJ/bit)")
    ax.set_title("Always-on energy cost")
    ax.grid(alpha=0.3, which="both")
    _distance_ticks(ax)

    handles, labels = axes[0, 0].get_legend_handles_labels()
    fig.legend(handles, labels, loc="upper center", ncol=5, frameon=False,
               bbox_to_anchor=(0.5, 1.03))
    fig.suptitle("Sweep 1: 1D distance and water turbidity "
                 "(D <= 1 km, 125 B, 200 bit/s offered)", y=1.08)
    _save(fig, core.FIGURES / "01_distance_turbidity.png")

    # Hardware scaling, kept as a separate result image.
    fig, axes = plt.subplots(1, 2, figsize=(7.4, 3.1))
    ax = axes[0]
    ax.axhline(2, color="#111111", ls="--", lw=1.2, label="acoustic: 2")
    for water in design.WATER:
        block = feasibility[(feasibility.water == water["name"])
                            & (feasibility.feasible)].sort_values("distance_m")
        if not block.empty:
            _water_line(ax, block.distance_m, block.modems,
                        water["name"], label=f"{water['name']} (2N)")
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_xlabel("D (m)")
    ax.set_ylabel("deployed modems")
    ax.set_title("Hardware count 2N vs 2")
    ax.grid(alpha=0.3, which="both")
    _distance_ticks(ax)
    _count_ticks(ax, [2, 5, 10, 20, 50, 100, 500])
    handles, labels = ax.get_legend_handles_labels()

    ax = axes[1]
    at_one_km = feasibility[np.isclose(feasibility.distance_m, 1000.0)]
    for water in design.WATER:
        block = at_one_km[at_one_km.water == water["name"]].sort_values("c")
        if block.empty:
            continue
        ax.plot(block.c, block.n_hops, marker="o", ms=5,
                color=WATER_COLORS[water["name"]], label=water["name"])
        bad = block[~block.feasible]
        if not bad.empty:
            ax.scatter(bad.c, bad.n_hops, marker="x", s=48,
                       color=WATER_COLORS[water["name"]])
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_xlabel("extinction c(395 nm) (1/m)")
    ax.set_ylabel("N at D = 1 km")
    ax.set_title("Relay density at 1 km")
    ax.grid(alpha=0.3, which="both")
    ax.xaxis.set_major_locator(FixedLocator([0.05, 0.1, 0.32, 1.64]))
    ax.xaxis.set_major_formatter(
        FuncFormatter(lambda x, _: f"{x:g}"))
    _count_ticks(ax, [25, 50, 100, 300, 500])
    fig.legend(handles, labels, loc="upper center", ncol=5, frameon=False,
               bbox_to_anchor=(0.5, 1.02))
    fig.suptitle("Sweep 1: relay and transceiver scaling", y=1.12)
    _save(fig, core.FIGURES / "02_hardware_scaling.png")


def plot_single_link() -> None:
    """Single-hop loss and PDR calibration behind d_max and d_work."""
    calibration_dir = core.DATA / "calibration_effective"
    if not calibration_dir.is_dir():
        calibration_dir = core.DATA / "calibration"
    cal = pd.read_csv(calibration_dir / "calibration_summary.csv")
    meta = pd.read_csv(calibration_dir / "calibration.csv")
    simulated = dict(zip(meta.water, meta.dmax_simulated_m))

    fig, axes = plt.subplots(1, 2, figsize=(7.8, 3.35),
                             constrained_layout=True, sharex=True)
    ax = axes[0]
    rows = []
    for water in design.WATER:
        name = water["name"]
        color = WATER_COLORS[name]
        c = water["c"]
        dmax = water["dmax_m"]
        dwork = water["d_work_m"]
        block = cal[cal.water == name].sort_values("distance_m")
        fail = block[block.pdr_mean < 0.95]
        next_fail = (float(fail.distance_m.min())
                     if not fail.empty
                     else min(100.0, 1.25 * dmax))
        far = min(100.0, max(1.05 * dmax, 1.10 * next_fail))
        d = np.geomspace(1.0, far, 300)
        loss = np.array([design.optical_loss_db(c, x) for x in d])
        ax.plot(d, loss, color=color, lw=1.6, alpha=0.95)

        tested = block[block.distance_m <= far]
        passed = tested[tested.pdr_mean >= 0.95]
        failed = tested[tested.pdr_mean < 0.95]
        ax.scatter(passed.distance_m,
                   [design.optical_loss_db(c, x) for x in passed.distance_m],
                   s=15, color=color, edgecolors="white", linewidths=0.35,
                   zorder=4)
        ax.scatter(failed.distance_m,
                   [design.optical_loss_db(c, x) for x in failed.distance_m],
                   s=20, facecolors="white", edgecolors=color,
                   linewidths=0.8, zorder=4)

        ax.scatter([dwork], [design.optical_loss_db(c, dwork)],
                   marker="*", s=95, color=color,
                   edgecolors="white", linewidths=0.45, zorder=6)
        ax.scatter([dmax], [design.optical_loss_db(c, dmax)],
                   marker="o", s=75, facecolors="none",
                   edgecolors=color, linewidths=1.4, zorder=5)

        pdr_dmax = float(
            block.iloc[(block.distance_m - dmax).abs().argmin()].pdr_mean)
        pdr_dwork = float(
            block.iloc[(block.distance_m - dwork).abs().argmin()].pdr_mean)
        rows.append({
            "water": name,
            "c": c,
            "dmax_simulated_m": simulated.get(name, dmax),
            "dmax_used_m": dmax,
            "d_work_m": dwork,
            "loss_at_dmax_db": design.optical_loss_db(c, dmax),
            "loss_at_dwork_db": design.optical_loss_db(c, dwork),
            "pdr_at_dmax": pdr_dmax,
            "pdr_at_dwork": pdr_dwork,
        })

    ax.axhspan(82.0, 86.0, color="#d9d9d9", alpha=0.45, zorder=0)
    ax.text(1.06, 87.0, "observed PDR cliff", fontsize=7,
            color="#666666")
    ax.set_xscale("log")
    ax.set_xlim(1.0, 100.0)
    ax.set_ylim(40.0, 110.0)
    ax.set_xlabel("single-hop distance d (m)")
    ax.set_ylabel("link loss (dB)")
    ax.set_title("Single-hop loss and simulated pass/fail")
    ax.grid(alpha=0.3, which="both")
    ax.xaxis.set_major_locator(FixedLocator([1, 2, 5, 10, 20, 50, 100]))
    ax.xaxis.set_major_formatter(FuncFormatter(lambda x, _: f"{x:g}"))
    marker_legend = [
        Line2D([0], [0], marker="o", color="none",
               markerfacecolor="#666666", markeredgecolor="white",
               markersize=4, label=r"PDR $\geq$ 0.95"),
        Line2D([0], [0], marker="o", color="none",
               markerfacecolor="white", markeredgecolor="#666666",
               markersize=4, label=r"PDR $<$ 0.95"),
        Line2D([0], [0], marker="*", color="none",
               markerfacecolor="#555555", markeredgecolor="white",
               markersize=9, label=r"$d_{\mathrm{work}}$"),
        Line2D([0], [0], marker="o", color="none",
               markerfacecolor="none", markeredgecolor="#555555",
               markersize=7, label=r"$d_{\max}$"),
    ]
    ax.legend(handles=marker_legend, loc="lower right", frameon=False,
              fontsize=7)

    ax = axes[1]
    ax.axhline(1.0, color="#dddddd", lw=0.8, zorder=0)
    ax.axhline(0.0, color="#dddddd", lw=0.8, zorder=0)
    for water in design.WATER:
        name = water["name"]
        color = WATER_COLORS[name]
        dmax = water["dmax_m"]
        block = cal[cal.water == name].sort_values("distance_m")
        fail = block[block.pdr_mean < 0.95]
        next_fail = (float(fail.distance_m.min())
                     if not fail.empty
                     else min(100.0, 1.25 * dmax))
        ax.axvspan(dmax, next_fail, color=color, alpha=0.10, lw=0, zorder=0)
        ax.vlines(dmax, 0.0, 1.0, color=color, lw=1.8, zorder=3)
        ax.vlines(next_fail, 0.0, 1.0, color=color, lw=1.0,
                  linestyle=":", alpha=0.75, zorder=2)
        ax.plot([dmax], [1.0], marker="o", ms=4, color=color, zorder=5)
        ax.plot([next_fail], [0.0], marker="o", ms=4,
                markerfacecolor="white", markeredgecolor=color, zorder=5)

    ax.text(1.05, 0.50,
            "solid: last pass\n"
            "dotted: first fail\n"
            "shaded: unresolved",
            fontsize=6.5, color="#666666", va="center")
    ax.set_xscale("log")
    ax.set_xlim(1.0, 100.0)
    ax.set_ylim(-0.03, 1.05)
    ax.set_yticks([0.0, 0.5, 1.0])
    ax.set_xlabel("single-hop distance d (m)")
    ax.set_ylabel("PDR")
    ax.set_title("Simulated PDR threshold")
    ax.grid(alpha=0.3, which="both")
    ax.xaxis.set_major_locator(FixedLocator([1, 2, 5, 10, 20, 50, 100]))
    ax.xaxis.set_major_formatter(FuncFormatter(lambda x, _: f"{x:g}"))

    handles = [Line2D([0], [0], color=WATER_COLORS[w["name"]], lw=1.8,
                      label=w["name"]) for w in design.WATER]
    fig.legend(handles=handles, loc="upper center", ncol=4, frameon=False,
               bbox_to_anchor=(0.5, 1.12))
    fig.suptitle("Simulated single-hop optical reach by water type "
                 "(125 B, 10 Mbit/s, 17 W)", y=1.19)
    summary = pd.DataFrame(rows)
    summary.to_csv(core.DATA / "single_link_summary.csv", index=False)
    _save(fig, core.FIGURES / "06_single_link_loss_pdr.png")


def _interp_crossing(x, y1, y2) -> float:
    x = np.asarray(x, dtype=float)
    y1 = np.asarray(y1, dtype=float)
    y2 = np.asarray(y2, dtype=float)
    mask = np.isfinite(y1) & np.isfinite(y2) & (y1 > 0) & (y2 > 0)
    x, y1, y2 = x[mask], y1[mask], y2[mask]
    if len(x) < 2:
        return np.nan
    diff = np.log10(y1) - np.log10(y2)
    for i in range(len(x) - 1):
        if diff[i] == 0:
            return x[i]
        if diff[i] * diff[i + 1] < 0:
            f = diff[i] / (diff[i] - diff[i + 1])
            lx = np.log10(x[i]) + f * (np.log10(x[i + 1]) - np.log10(x[i]))
            return 10 ** lx
    return np.nan


def plot_sweep2() -> None:
    summary = pd.read_csv(core.DATA / "sweep2" / "sweep2_summary.csv")
    aco = summary[summary.technology == "acoustic"].sort_values("offered_bps")
    opt = summary[summary.technology == "optical"].sort_values("offered_bps")
    opt_label = f"optical (N = {int(opt.n_hops.iloc[0])})"

    fig, axes = plt.subplots(2, 2, figsize=(7.8, 5.9), sharex=True,
                             constrained_layout=True)
    ax = axes[0, 0]
    ax.plot(aco.offered_bps, aco.goodput_bps_mean,
            **TECH_STYLE["acoustic"], label="acoustic")
    ax.plot(opt.offered_bps, opt.goodput_bps_mean,
            **TECH_STYLE["optical"], label=opt_label)
    ax.plot(opt.offered_bps, opt.offered_bps, color="#999999", ls=":",
            lw=1, label="offered = delivered")
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_ylabel("goodput (bit/s)")
    ax.set_title("Delivered rate")
    ax.grid(alpha=0.3, which="both")

    ax = axes[0, 1]
    ax.plot(aco.offered_bps, aco.energy_per_bit_j_mean * 1e3,
            **TECH_STYLE["acoustic"], label="acoustic total")
    ax.plot(opt.offered_bps, opt.energy_per_bit_j_mean * 1e3,
            **TECH_STYLE["optical"], label="optical total")
    ax.plot(opt.offered_bps,
            opt.idle_floor_w / opt.goodput_bps_mean * 1e3,
            color="#0077b6", ls=":", lw=1.2, label="optical idle floor")
    crossing = _interp_crossing(
        opt.offered_bps, opt.energy_per_bit_j_mean, aco.energy_per_bit_j_mean)
    if np.isfinite(crossing):
        ax.axvline(crossing, color="#444444", ls="-.", lw=1)
        ax.annotate(f"crossover ~{crossing / 1e3:.1f} kbit/s",
                    xy=(crossing, ax.get_ylim()[1] * 0.25),
                    xytext=(4, -4), textcoords="offset points", fontsize=8)
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_ylabel("energy per delivered bit (mJ/bit)")
    ax.set_title("Always-on energy per bit")
    ax.grid(alpha=0.3, which="both")

    ax = axes[1, 0]
    ax.plot(aco.offered_bps, aco.pdr_mean, **TECH_STYLE["acoustic"],
            label="acoustic")
    ax.plot(opt.offered_bps, opt.pdr_mean, **TECH_STYLE["optical"],
            label=opt_label)
    ax.set_xscale("log")
    ax.set_ylim(-0.02, 1.05)
    ax.set_xlabel("offered load (bit/s)")
    ax.set_ylabel("PDR")
    ax.set_title("Saturation and loss")
    ax.grid(alpha=0.3, which="both")

    ax = axes[1, 1]
    ax.plot(aco.offered_bps, aco.delay_p95_s_mean, **TECH_STYLE["acoustic"],
            label="acoustic p95")
    ax.plot(opt.offered_bps, opt.delay_p95_s_mean, **TECH_STYLE["optical"],
            label="optical p95")
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_xlabel("offered load (bit/s)")
    ax.set_ylabel("95th-percentile delay (s)")
    ax.set_title("Tail latency")
    ax.grid(alpha=0.3, which="both")

    handles, labels = axes[0, 1].get_legend_handles_labels()
    fig.legend(handles, labels, loc="upper center", ncol=5, frameon=False,
               bbox_to_anchor=(0.5, 1.03))
    fig.suptitle(f"Sweep 2: load sweep at D = {sweeps.SWEEP2_DISTANCE_M:g} m, "
                 "pure sea", y=1.08)
    _save(fig, core.FIGURES / "03_load_energy.png")


def plot_sweep3() -> None:
    curves = pd.read_csv(core.DATA / "sweep3" / "sweep3_sway_curves.csv")
    fig, axes = plt.subplots(1, 2, figsize=(7.6, 3.2))
    ax = axes[0]
    for n_hops in (20, 30, 40, 50):
        block = curves[curves.n_hops == n_hops].sort_values("sigma_deg")
        ax.plot(block.sigma_deg, np.maximum(block.p_e2e_out, 1e-7),
                lw=1.5, label=f"N = {n_hops}")
    ax.axhline(0.05, color="#999999", ls=":", lw=1)
    ax.text(0.4, 0.057, "5 % outage", fontsize=8, color="#666666")
    ax.set_yscale("log")
    ax.set_xlim(0, 20)
    ax.set_ylim(1e-7, 1.1)
    ax.set_xlabel("per-node sway sigma (deg)")
    ax.set_ylabel("end-to-end outage")
    ax.set_title("Cumulative outage")
    ax.grid(alpha=0.3, which="both")
    ax.legend(frameon=False, loc="lower right")

    ax = axes[1]
    pivot = curves.pivot_table(index="n_hops", columns="sigma_deg",
                               values="p_e2e_out")
    mesh = ax.pcolormesh(pivot.columns, pivot.index, pivot.values,
                         shading="auto", cmap="magma_r", vmin=0, vmax=1)
    ax.contour(pivot.columns, pivot.index, pivot.values,
               levels=[0.01, 0.05, 0.10], colors="white", linewidths=0.7)
    ax.set_xlabel("per-node sway sigma (deg)")
    ax.set_ylabel("hop count N")
    ax.set_title("Outage map (white: 1, 5, 10 %)")
    fig.colorbar(mesh, ax=ax, label="end-to-end outage")
    fig.suptitle("Sweep 3: pointing sway at D = 1 km "
                 "(geometric model; DESERT anchor at sigma = 0)", y=1.04)
    _save(fig, core.FIGURES / "04_sway_outage.png")


def plot_sweep4() -> None:
    summary = pd.read_csv(core.DATA / "sweep4" / "sweep4_summary.csv")
    aco = summary[summary.technology == "acoustic"]
    opt = summary[summary.technology == "optical"]

    fig, axes = plt.subplots(2, 2, figsize=(7.8, 6.2),
                             constrained_layout=True)
    ax = axes[0, 0]
    for tech, block in (("acoustic", aco), ("optical", opt)):
        block = block[block.distance_m == 1000].sort_values("packet_bytes")
        style = TECH_STYLE[tech]
        ax.plot(block.packet_bytes, block.delay_mean_s_mean,
                color=style["color"], ls=style["ls"], marker=style["marker"],
                ms=3.5, label=f"{tech} mean")
        ax.plot(block.packet_bytes, block.delay_p95_s_mean,
                color=style["color"], ls=":", lw=1.2,
                label=f"{tech} p95")
    ax.set_xscale("log", base=2)
    ax.set_yscale("log")
    ax.set_xlabel("payload Lp (byte)")
    ax.set_ylabel("delay (s)")
    ax.set_title("Latency vs packet size at D = 1 km")
    ax.grid(alpha=0.3, which="both")
    ax.legend(frameon=False, ncol=2, fontsize=7)

    ax = axes[0, 1]
    for packet in (125, 1024):
        for tech, block in (("acoustic", aco), ("optical", opt)):
            block = block[block.packet_bytes == packet].sort_values("distance_m")
            style = TECH_STYLE[tech]
            ax.plot(block.distance_m, block.delay_mean_s_mean,
                    color=style["color"], ls=style["ls"],
                    marker=style["marker"], ms=3.5,
                    label=f"{tech}, {packet} B")
    ax.set_xscale("log")
    ax.set_yscale("log")
    ax.set_xlabel("D (m)")
    ax.set_ylabel("mean delay (s)")
    ax.set_title("Latency vs distance")
    ax.grid(alpha=0.3, which="both")
    ax.legend(frameon=False, fontsize=7)

    ax = axes[1, 0]
    for tech, block in (("acoustic", aco), ("optical", opt)):
        block = block[block.distance_m == 1000].sort_values("packet_bytes")
        style = TECH_STYLE[tech]
        ax.plot(block.packet_bytes, block.pdr_mean,
                color=style["color"], ls=style["ls"], marker=style["marker"],
                ms=3.5, label=tech)
    ax.set_xscale("log", base=2)
    ax.set_ylim(-0.02, 1.05)
    ax.set_xlabel("payload Lp (byte)")
    ax.set_ylabel("PDR")
    ax.set_title("Delivery vs packet size at D = 1 km")
    ax.grid(alpha=0.3, which="both")
    ax.legend(frameon=False)

    ax = axes[1, 1]
    for tech, block in (("acoustic", aco), ("optical", opt)):
        block = block[block.distance_m == 1000].sort_values("packet_bytes")
        style = TECH_STYLE[tech]
        ax.plot(block.packet_bytes, block.energy_per_bit_j_mean * 1e3,
                color=style["color"], ls=style["ls"], marker=style["marker"],
                ms=3.5, label=tech)
    ax.set_xscale("log", base=2)
    ax.set_yscale("log")
    ax.set_xlabel("payload Lp (byte)")
    ax.set_ylabel("energy per bit (mJ/bit)")
    ax.set_title("Energy vs packet size at D = 1 km")
    ax.grid(alpha=0.3, which="both")
    ax.legend(frameon=False)

    fig.suptitle("Sweep 4: packet size, serialization and store-and-forward",
                 y=1.02)
    _save(fig, core.FIGURES / "05_packet_size_latency.png")


def all_figures() -> None:
    plot_sweep1()
    plot_single_link()
    plot_sweep2()
    plot_sweep3()
    plot_sweep4()
