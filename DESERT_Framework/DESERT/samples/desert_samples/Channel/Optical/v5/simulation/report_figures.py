#!/usr/bin/env python3
"""Build the final report's data extracts and single-panel figures."""

from __future__ import annotations

import os
import shutil
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch
import numpy as np
import pandas as pd

import core
import design
import headline

plt.rcParams.update({
    "font.size": 9,
    "axes.titlesize": 10,
    "axes.labelsize": 9,
    "legend.fontsize": 7.5,
    "figure.dpi": 200,
    "savefig.dpi": 200,
    "savefig.bbox": "tight",
    "savefig.pad_inches": 0.06,
    "axes.axisbelow": True,
})

TECH_STYLE = {
    "acoustic": {"color": "#111111", "ls": "--", "marker": "s",
                 "label": "acoustic (1 hop)"},
    "optical": {"color": "#0077b6", "ls": "-", "marker": "o",
                "label": "optical"},
}
WATER_COLORS = {
    "pure sea": "#0077b6",
    "clear ocean": "#00b4d8",
    "coastal": "#e76f51",
    "turbid harbor": "#7f3b08",
}

# The headline chain plan; every label below derives from it so the figures
# cannot drift from the campaign configuration.
N_HOPS, HOP_M = design.optical_plan(
    design.WATER_BY_NAME["pure sea"], headline.REPORT_DISTANCE_M)
TECH_STYLE["optical"]["label"] = f"optical ({N_HOPS} hops)"

# The DESERT sample lives below the outer report project. Allow an override for
# unusual checkout layouts, but keep the default automatic.  v5 writes to its
# own reportV5 drop zone: the v4 report project is never touched.
_DEFAULT_REPORT = Path(__file__).resolve().parents[9] / "reportV5"
REPORT_DIR = Path(os.environ.get("REPORT_DIR", _DEFAULT_REPORT))
REPORT_DATA = REPORT_DIR / "data"
REPORT_FIGURES = REPORT_DIR / "figures"

# One figure per panel; half-width charts render at ~48 % of the text width.
HALF = (4.0, 2.9)


def _save(fig, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(path)
    plt.close(fig)
    print(f"wrote {path}")


def _copy_data() -> None:
    """Copy the small, report-facing CSVs into the report data directory."""
    pairs = (
        (core.DATA / "calibration_effective" / "calibration.csv",
         REPORT_DATA / "calibration" / "effective_power_calibration.csv"),
        (core.DATA / "headline_load" / "headline_load_runs.csv",
         REPORT_DATA / "headline_load" / "headline_load_runs.csv"),
        (core.DATA / "headline_load" / "headline_load_summary.csv",
         REPORT_DATA / "headline_load" / "headline_load_summary.csv"),
        (core.DATA / "headline_load" / "load_thresholds.csv",
         REPORT_DATA / "headline_load" / "load_thresholds.csv"),
        (core.DATA / "headline_packet" / "headline_packet_runs.csv",
         REPORT_DATA / "headline_packet" / "headline_packet_runs.csv"),
        (core.DATA / "headline_packet" / "headline_packet_summary.csv",
         REPORT_DATA / "headline_packet" / "headline_packet_summary.csv"),
        (core.DATA / "deployment" / "deployment.csv",
         REPORT_DATA / "deployment" / "deployment.csv"),
    )
    for source, target in pairs:
        if not source.is_file():
            raise FileNotFoundError(
                f"missing campaign output: {source}; run `run.py headline`")
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
        print(f"copied {source.name} -> {target}")


def _half_panel():
    fig, ax = plt.subplots(figsize=HALF, constrained_layout=True)
    return fig, ax


def _finish(ax, xlabel, ylabel, logx=True, logy=True,
            xmargin=0.14, ymargin=0.14):
    # Titles are deliberately omitted from the images: the report captions
    # name and describe every panel.
    if logx:
        ax.set_xscale("log")
    if logy:
        ax.set_yscale("log")
    ax.margins(x=xmargin, y=ymargin)
    ax.set_xlabel(xlabel)
    ax.set_ylabel(ylabel)
    ax.grid(alpha=0.3, which="both", linewidth=0.5)


def _tech_plot(ax, block, x, y, yerr):
    for tech in ("acoustic", "optical"):
        rows = block[block.technology == tech].sort_values(x)
        style = TECH_STYLE[tech]
        ax.errorbar(rows[x], rows[y], yerr=rows[yerr],
                    color=style["color"], ls=style["ls"],
                    marker=style["marker"], ms=3.4, lw=1.4,
                    capsize=2, elinewidth=0.8, label=style["label"])


def _crossing(thresholds: pd.DataFrame) -> float | None:
    value = thresholds.loc[
        thresholds.technology == "energy_crossover", "energy_crossover_bps"]
    if value.empty or not np.isfinite(float(value.iloc[0])):
        return None
    return float(value.iloc[0])


# --------------------------------------------------------------------------
# Topology schematics (full width, one per architecture)
# --------------------------------------------------------------------------

def _topology_acoustic() -> None:
    fig, ax = plt.subplots(figsize=(7.6, 1.45), constrained_layout=True)
    ax.set_xlim(-0.06, 1.06)
    ax.set_ylim(-0.62, 0.62)
    ax.plot([0, 1], [0, 0], color="#111111", lw=2, zorder=2)
    ax.scatter([0, 1], [0, 0], s=85, color="#111111", zorder=3)
    ax.annotate("source (TX)", (0, 0), xytext=(0, 0.22),
                ha="center", fontsize=8.5)
    ax.annotate("sink (RX)", (1, 0), xytext=(1, 0.22),
                ha="center", fontsize=8.5)
    ax.annotate("", xy=(0.82, 0), xytext=(0.18, 0),
                arrowprops=dict(arrowstyle="->", lw=1.4, color="#555555"))
    ax.text(0.5, -0.22,
            f"one water hop, D = {headline.REPORT_DISTANCE_M:g} m, 2 modems",
            ha="center", fontsize=8, color="#444444")
    ax.axis("off")
    _save(fig, REPORT_FIGURES / "fig_topology_acoustic.png")


def _topology_optical() -> None:
    fig, ax = plt.subplots(figsize=(7.6, 2.05), constrained_layout=True)
    ax.set_xlim(-0.06, 1.06)
    ax.set_ylim(-0.72, 0.72)

    n_hops, hop_m = N_HOPS, HOP_M
    x = [0.0, 0.25, 0.5, 0.75, 1.0]

    ax.plot([0.0, 1.0], [0, 0], color="#d0d0d0", lw=1.2, zorder=0)
    ax.scatter([x[0], x[-1]], [0, 0], s=85, color="#0077b6", zorder=3)
    ax.annotate("source", (x[0], 0), xytext=(x[0], 0.42),
                ha="center", fontsize=8.5)
    ax.annotate("sink", (x[-1], 0), xytext=(x[-1], 0.42),
                ha="center", fontsize=8.5)

    box_w, box_h = 0.13, 0.26
    for xi in x[1:-1]:
        box = FancyBboxPatch(
            (xi - box_w / 2, -box_h / 2), box_w, box_h,
            boxstyle="round,pad=0.012,rounding_size=0.02",
            linewidth=1.0, edgecolor="#0077b6", facecolor="white", zorder=2)
        ax.add_patch(box)
        ax.text(xi, 0, "RX│TX", ha="center", va="center",
                fontsize=7.2, color="#0077b6")

    # Arrows across every hop, from element edge to element edge.
    edges = [x[0] + 0.035] + [xi + box_w / 2 for xi in x[1:-1]]
    starts = [xi - box_w / 2 for xi in x[1:-1]] + [x[-1] - 0.035]
    for start, end in zip(edges, starts):
        ax.annotate("", xy=(end, 0), xytext=(start, 0),
                    arrowprops=dict(arrowstyle="->", lw=1.2,
                                    color="#0077b6"))

    ax.text(0.5, -0.40,
            f"N = {n_hops} water hops of {hop_m:.2f} m  ·  "
            f"2N = {2 * n_hops} modems  ·  static routes, always on",
            ha="center", fontsize=8, color="#444444")
    ax.axis("off")
    _save(fig, REPORT_FIGURES / "fig_topology_optical.png")


# --------------------------------------------------------------------------
# Load sweep: four single-panel charts
# --------------------------------------------------------------------------

def _fig_goodput(summary: pd.DataFrame) -> None:
    fig, ax = _half_panel()
    _tech_plot(ax, summary, "offered_bps", "goodput_bps_mean",
               "goodput_bps_ci95")
    loads = summary.offered_bps.unique()
    ax.plot(loads, loads, color="#999999", ls=":", lw=1,
            label="offered = delivered")
    _finish(ax, "offered load (bit/s)", "delivered goodput (bit/s)")
    ax.legend(frameon=False, loc="upper left")
    _save(fig, REPORT_FIGURES / "fig_load_goodput.png")


def _fig_pdr(summary: pd.DataFrame) -> None:
    fig, ax = _half_panel()
    for tech in ("acoustic", "optical"):
        rows = summary[summary.technology == tech].sort_values("offered_bps")
        style = TECH_STYLE[tech]
        lower = (rows.pdr - rows.pdr_lower95).clip(lower=0)
        upper = (rows.pdr_upper95 - rows.pdr).clip(lower=0)
        ax.errorbar(rows.offered_bps, rows.pdr, yerr=(lower, upper),
                    color=style["color"], ls=style["ls"],
                    marker=style["marker"], ms=3.4, lw=1.4,
                    capsize=2, elinewidth=0.8, label=style["label"])
    ax.axhline(0.95, color="#777777", ls=":", lw=1,
               label="PDR = 0.95 target")
    ax.set_xscale("log")
    ax.set_ylim(-0.02, 1.06)
    ax.set_xlabel("offered load (bit/s)")
    ax.set_ylabel("aggregate PDR")
    ax.grid(alpha=0.3, which="both", linewidth=0.5)
    ax.legend(frameon=False, loc="lower left", fontsize=7)
    _save(fig, REPORT_FIGURES / "fig_load_pdr.png")


def _fig_latency(summary: pd.DataFrame) -> None:
    fig, ax = _half_panel()
    _tech_plot(ax, summary, "offered_bps", "delay_p95_s_mean",
               "delay_p95_s_ci95")
    ax.axhline(0.1, color="#777777", ls=":", lw=1)
    ax.axhline(1.0, color="#777777", ls="-.", lw=0.9)
    ax.text(0.015, 0.107, "100 ms budget",
            transform=ax.get_yaxis_transform(),
            ha="left", va="bottom", fontsize=7, color="#555555")
    ax.text(0.015, 1.07, "1 s budget",
            transform=ax.get_yaxis_transform(),
            ha="left", va="bottom", fontsize=7, color="#555555")
    _finish(ax, "offered load (bit/s)", "mean run-level p95 delay (s)")
    ax.legend(frameon=False, loc="best")
    _save(fig, REPORT_FIGURES / "fig_load_latency.png")


def _fig_energy_load(summary: pd.DataFrame,
                     thresholds: pd.DataFrame) -> None:
    fig, ax = _half_panel()
    _tech_plot(ax, summary, "offered_bps", "total_energy_per_bit_j",
               "energy_per_bit_j_ci95")
    crossing = _crossing(thresholds)
    if crossing is not None:
        pdr_row = thresholds.loc[thresholds.technology == "energy_crossover",
                                 "acoustic_pdr_at_crossing_upper"]
        pdr_note = ""
        if not pdr_row.empty:
            pdr_upper = float(pdr_row.iloc[0])
            if np.isfinite(pdr_upper):
                pdr_note = f", acoustic PDR only {pdr_upper * 100:.0f}%"
        ax.axvline(crossing, color="#444444", ls="-.", lw=1.0)
        ax.text(0.035, 0.04,
                f"crossing ≈ {crossing / 1e3:.1f} kbit/s\n"
                f"(descriptive{pdr_note})",
                transform=ax.transAxes, ha="left", va="bottom",
                fontsize=7, color="#333333")
    _finish(ax, "offered load (bit/s)", "energy per delivered bit (J/bit)")
    ax.legend(frameon=False, loc="upper right")
    _save(fig, REPORT_FIGURES / "fig_load_energy.png")


def _fig_energy_breakdown(summary: pd.DataFrame) -> None:
    fig, ax = _half_panel()
    rows = summary[summary.technology == "optical"].sort_values("offered_bps")
    ax.plot(rows.offered_bps, rows.active_energy_per_bit_j,
            color="#0077b6", ls="-", marker="o", ms=3.4, lw=1.4,
            label="active transmission")
    ax.plot(rows.offered_bps, rows.idle_energy_per_bit_j,
            color="#5fa8d3", ls="--", marker="s", ms=3.4, lw=1.4,
            label="always-on idle")
    _finish(ax, "offered load (bit/s)", "optical energy per bit (J/bit)")
    ax.legend(frameon=False, loc="best")
    _save(fig, REPORT_FIGURES / "fig_energy_breakdown.png")


# --------------------------------------------------------------------------
# Packet-size sweep: two single-panel charts
# --------------------------------------------------------------------------

def _fig_packet(summary: pd.DataFrame) -> None:
    panels = (
        ("delay_mean_s_mean", "delay_mean_s_ci95",
         "mean delay (s)", "fig_packet_mean.png"),
        ("delay_p95_s_mean", "delay_p95_s_ci95",
         "mean run-level p95 delay (s)", "fig_packet_p95.png"),
    )
    for value, error, ylabel, name in panels:
        fig, ax = _half_panel()
        _tech_plot(ax, summary, "packet_bytes", value, error)
        _finish(ax, "application payload (byte)", ylabel,
                logx=False, logy=True)
        ax.set_xscale("log", base=2)
        ax.set_xticks(sorted(summary.packet_bytes.unique()))
        ax.set_xticklabels([str(int(v)) for v in
                            sorted(summary.packet_bytes.unique())])
        ax.minorticks_off()
        ax.legend(frameon=False, loc="best")
        _save(fig, REPORT_FIGURES / name)


# --------------------------------------------------------------------------
# Deployment sensitivity: two single-panel charts
# --------------------------------------------------------------------------

def _fig_deployment(deployment: pd.DataFrame) -> None:
    labels = [w["name"] for w in design.WATER]
    colors = [WATER_COLORS[name] for name in labels]

    fig, ax = plt.subplots(figsize=(4.4, 3.0), constrained_layout=True)
    modems = [int(deployment.loc[deployment.water == name,
                                 "modems"].iloc[0]) for name in labels]
    bars = ax.bar(labels, modems, color=colors, edgecolor="#444444",
                  linewidth=0.5, width=0.72)
    for bar, value in zip(bars, modems):
        ax.text(bar.get_x() + bar.get_width() / 2, value * 1.08, f"{value}",
                ha="center", va="bottom", fontsize=7.5,
                linespacing=0.95)
    ax.axhline(2, color="#111111", ls="--", lw=1.2,
               label="acoustic baseline: 2 modems")
    ax.set_yscale("log")
    ax.set_ylim(1, 1200)
    ax.set_ylabel(f"optical modems required at "
                   f"{headline.REPORT_DISTANCE_M:g} m")
    ax.tick_params(axis="x", rotation=15)
    for label in ax.get_xticklabels():
        label.set_ha("right")
    ax.grid(axis="y", alpha=0.3, which="both", linewidth=0.5)
    ax.legend(frameon=False, loc="upper left")
    _save(fig, REPORT_FIGURES / "fig_deploy_modems.png")

    fig, ax = plt.subplots(figsize=(4.4, 3.0), constrained_layout=True)
    hops = [int(deployment.loc[deployment.water == name,
                                "n_hops"].iloc[0]) for name in labels]
    lengths = [float(deployment.loc[deployment.water == name,
                                     "hop_m"].iloc[0]) for name in labels]
    ax.bar(labels, lengths, color=colors, edgecolor="#444444",
           linewidth=0.5, width=0.72)
    for x, (count, length) in enumerate(zip(hops, lengths)):
        ax.text(x, length * 1.04, f"N = {count}", ha="center",
                va="bottom", fontsize=8)
    ax.set_ylim(0, max(lengths) * 1.30)
    ax.set_ylabel("nominal working hop (m)")
    ax.tick_params(axis="x", rotation=15)
    for label in ax.get_xticklabels():
        label.set_ha("right")
    ax.grid(axis="y", alpha=0.3, linewidth=0.5)
    _save(fig, REPORT_FIGURES / "fig_deploy_hop.png")


def make_report_assets() -> None:
    """Copy report data and rebuild all report-facing figures."""
    _copy_data()

    load_summary = pd.read_csv(
        REPORT_DATA / "headline_load" / "headline_load_summary.csv")
    thresholds = pd.read_csv(
        REPORT_DATA / "headline_load" / "load_thresholds.csv")
    packet_summary = pd.read_csv(
        REPORT_DATA / "headline_packet" / "headline_packet_summary.csv")
    deployment = pd.read_csv(REPORT_DATA / "deployment" / "deployment.csv")

    _topology_acoustic()
    _topology_optical()
    _fig_goodput(load_summary)
    _fig_pdr(load_summary)
    _fig_latency(load_summary)
    _fig_energy_load(load_summary, thresholds)
    _fig_energy_breakdown(load_summary)
    _fig_packet(packet_summary)
    _fig_deployment(deployment)


if __name__ == "__main__":
    make_report_assets()
