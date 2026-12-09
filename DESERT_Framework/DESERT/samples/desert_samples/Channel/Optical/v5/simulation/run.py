#!/usr/bin/env python3
"""Single entry point for the 1D always-on acoustic/optical study."""

from __future__ import annotations

import argparse
import sys

import figures
import headline
import quick
import report_figures
import sweeps


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Run or plot the 1D always-on comparison.")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("headline", help="fixed-500 m load, packet and deployment study")
    sub.add_parser("headline-load", help="fixed-500 m offered-load campaign")
    sub.add_parser("headline-packet", help="fixed-500 m packet-size campaign")
    sub.add_parser("report-figures", help="copy data and build report figures")
    sub.add_parser("calibrate", help="one-hop optical reach calibration")
    sub.add_parser("calibrate-effective", help="calibrate effective optical PHY power")
    sub.add_parser("sweep1", help="distance x water turbidity")
    sub.add_parser("sweep2", help="offered load x always-on energy")
    sub.add_parser("sweep3", help="hop count x pointing sway")
    sub.add_parser("sweep4", help="packet size x distance")
    sub.add_parser("figures", help="rebuild all figures from stored data")
    sub.add_parser("all", help="run all sweeps and rebuild figures")

    quick_cmd = sub.add_parser(
        "quick", help="run one preset from presets.yaml (no name: list them)")
    quick_cmd.add_argument("name", nargs="?", help="preset name")
    quick_cmd.add_argument(
        "overrides", nargs="*", metavar="key=value",
        help="temporary overrides, e.g. distance_m=1000 seed=3")

    args = parser.parse_args()
    if args.command == "quick":
        try:
            if args.name is None:
                quick.list_presets()
            else:
                quick.run_quick(args.name, args.overrides)
        except quick.QuickError as exc:
            sys.exit(f"error: {exc}")
    elif args.command == "headline":
        headline.headline()
    elif args.command == "headline-load":
        headline.run_load()
    elif args.command == "headline-packet":
        headline.run_packet()
    elif args.command == "report-figures":
        report_figures.make_report_assets()
    elif args.command == "calibrate":
        sweeps.calibrate()
    elif args.command == "calibrate-effective":
        sweeps.calibrate_effective_power()
    elif args.command == "sweep1":
        sweeps.sweep1()
    elif args.command == "sweep2":
        sweeps.sweep2()
    elif args.command == "sweep3":
        sweeps.sweep3()
    elif args.command == "sweep4":
        sweeps.sweep4()
    elif args.command == "figures":
        figures.all_figures()
    elif args.command == "all":
        sweeps.all_sweeps()
        figures.all_figures()


if __name__ == "__main__":
    main()
