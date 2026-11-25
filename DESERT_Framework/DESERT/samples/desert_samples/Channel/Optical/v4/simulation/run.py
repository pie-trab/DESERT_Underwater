#!/usr/bin/env python3
"""Single entry point for the v4 1D always-on acoustic/optical study."""

from __future__ import annotations

import argparse

import figures
import sweeps


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Run or plot the v4 1D always-on comparison.")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("calibrate", help="one-hop optical reach calibration")
    sub.add_parser("sweep1", help="distance x water turbidity")
    sub.add_parser("sweep2", help="offered load x always-on energy")
    sub.add_parser("sweep3", help="hop count x pointing sway")
    sub.add_parser("sweep4", help="packet size x distance")
    sub.add_parser("figures", help="rebuild all figures from stored data")
    sub.add_parser("all", help="run all sweeps and rebuild figures")

    args = parser.parse_args()
    if args.command == "calibrate":
        sweeps.calibrate()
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
