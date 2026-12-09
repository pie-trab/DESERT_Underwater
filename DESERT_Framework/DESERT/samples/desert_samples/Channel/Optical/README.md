# Acoustic vs. multi-hop optical benchmark

Five generations of the same study live here. `original/` is the first
notebook-driven workflow; `v2/` is the consolidated, script-driven study;
`v3/` is a simulation-only variant with dual-modem optical relay nodes;
`v4/` is the 1D always-on, 1 km-max study under TDMA with the four paper
sweeps and ready-to-view result images; `v5/` switches both arms from
TDMA to CSMA/ALOHA — the optical chain with ACK, exponential backoff and
timings derived from the optical airtime (removing the old 64 kbit/s
TDMA pipeline bound), the acoustic baseline on the simple NO-ACK layout
of `test_uwmodamodem.tcl`. They are kept separate on purpose: the models,
Tcl scripts and outputs are not interchangeable.

```
Optical/
├── original/                  first-generation benchmark
│   ├── acoustic_vs_multihop_optical_full_sweeps.ipynb
│   ├── run_optical_acoustic_comparison.py
│   ├── multi_hop_optical_tdma.tcl
│   ├── multi_hop_optical_tdma_beampattern.tcl
│   ├── single_link_comp.tcl
│   ├── multi_hop_optical_tdma_opt.yaml
│   ├── get-config.tcl
│   ├── archive/               superseded scripts and early snapshots
│   ├── results/               generated data (git-excluded)
│   └── reports/               local write-ups (git-excluded)
├── v2/                        consolidated benchmark
│   ├── simulation/            one runner, scenarios, data, check
│   ├── paper/                 Typst manuscript, figures, tables
│   ├── docs/EXPERIMENT.md     method, results, limitations
│   └── README.md
├── v3/                        dual-modem optical relay nodes
│   ├── simulation/            distance/load/turbidity/energy stages
│   ├── docs/DESIGN.md         node model, rationale, limitations
│   └── README.md
├── v4/                        1D always-on, max 1 km, four paper sweeps (TDMA)
│   ├── simulation/            run.py, core.py, sweeps.py, figures.py
│   ├── data/                  derived CSV data
│   ├── figures/               result PNGs
│   ├── docs/METHOD.md         equations, stack, limitations
│   └── README.md
└── v5/                        CSMA/ALOHA edition: optical backoff, no-ACK acoustic
    ├── simulation/            scenarios + runner with CSMA metrics
    ├── data/                  regenerated CSMA/ALOHA campaign CSVs
    ├── figures/               regenerated result PNGs
    ├── docs/METHOD.md         MAC timing derivations, ALOHA ceiling
    └── README.md
```

## original/

`results/` keeps the historical outputs, nothing was renamed inside it:

| Path | Contents |
|---|---|
| `results/notebook_full/` | archived full notebook run (~7.8 GB) plus the tracked `comparison_*.png` plots |
| `results/runner_full_20261103/` | `run_optical_acoustic_comparison.py` full sweep (~246 MB) |
| `results/legacy_snapshots/` | older per-period PNG snapshots (~739 MB) |
| `results/optical_acoustic_comparison_results_*/` | committed per-period plot sets (the suffix is the CBR period in seconds) |
| `results/misc/out.txt` | stray console log kept for reference |

Run the notebook from `original/`. It writes to `results/notebook_rerun/`
so that the archived `results/notebook_full/` dataset is never overwritten.
A single simulation can also be run directly:

```console
$ source <install-dir>/environment
$ cd original
$ ns multi_hop_optical_tdma.tcl 1 0.25 125 25.0 1.0 -10 2
```

`multi_hop_optical_tdma_beampattern.tcl` reads the LUTs from
`../../../dbs/` (relative to `original/`). Scripts in `archive/` still use
their original working-directory assumptions and are kept only as history.

## v2/

`v2/` is the consolidated study. It contains one simulation entry point,
three scenario scripts, committed derived data and the Typst paper.

```console
$ source <install-dir>/environment
$ cd v2

$ python3 simulation/run.py distance --phase main
$ python3 simulation/run.py turbidity --stage calibrate
$ python3 simulation/run.py turbidity --stage main
$ python3 simulation/run.py diagnostic --phase main
$ python3 simulation/run.py energy
$ python3 simulation/run.py paper
$ simulation/check.sh
```

Pilot runs use `--phase pilot` or `--stage pilot`. Derived data are in
`simulation/data/final/`; raw logs go to `simulation/data/raw/` and are not
committed. The final paper is in `paper/` and is written in Typst. See
`docs/EXPERIMENT.md` for parameters, results and limitations.

## v3/

`v3/` is a simulation-only variant of `v2/`. Every relay is one physical node
with two optical modem heads (upstream receive, downstream transmit) under a
shared IP layer, instead of v2's single head. It answers the hardware-realism
question without the old two-node-per-relay artifacts: no synthetic 1 m
intra-relay water hop and no extra TDMA slot. Results are bit-identical to v2
in PDR, delay, active energy and frame duration, at twice the modem count.
See `v3/README.md` and `v3/docs/DESIGN.md`.

```console
$ source <install-dir>/environment
$ cd v3
$ python3 simulation/run.py distance --phase main
$ python3 simulation/run.py load
$ python3 simulation/run.py turbidity
$ python3 simulation/run.py energy
$ PYTHON=python3 simulation/check.sh
```

## v4/

`v4/` is the compact 1D always-on study: distances up to 1 km, four water
profiles, a single acoustic hop versus an `N`-hop dual-head optical chain
with `2N` modems, and the four paper sweeps (distance/turbidity, load/energy,
hop-count/sway, packet-size/distance). It writes six PNGs to `v4/figures/`.

```console
$ cd v4
$ python3 simulation/run.py all
$ python3 simulation/check.py
```

The stock DESERT optical channel has no native angular-sway input and no
energy/sleep module. The sway sweep is an explicit geometric model, and
energy is computed from MAC TX counts with the configured power table; see
`v4/README.md` and `v4/docs/METHOD.md` for the exact scope.

## v5/

`v5/` is the CSMA/ALOHA edition of v4: same topology, water model, optical
PHY, calibration and campaign structure, but no TDMA anywhere. The optical
chain's dual-head relays run `Module/UW/CSMA_ALOHA` with acknowledgements
and an exponential backoff whose timings the scenario derives from the
packet airtime and the one-hop propagation delay (DESERT's stock
acoustic-scale defaults — 0.5 s listen, 5 s ACK wait — are demonstrated as
a preset to be exactly the delay pathology the derivation removes). The
acoustic baseline is rebuilt on the layout of `PHY/test_uwmodamodem.tcl`:
a simple CBR stack over a NO-ACK `CSMA_ALOHA` MAC, so its ceiling is the
PHY serialization rate instead of a TDMA frame. The offered-load grid
extends to 5 Mbit/s to bracket the new optical service knee.

```console
$ cd v5
$ python3 simulation/run.py calibrate-effective
$ python3 simulation/run.py headline
$ python3 simulation/run.py report-figures
$ python3 simulation/check.py
$ python3 simulation/run.py quick optical-aloha-stock-timing   # demo
```

The stock DESERT optical PHY marks any concurrent received power as
fatal, so the whole chain is one collision domain and the measured
saturation is the ALOHA-efficiency ceiling of that model; see
`v5/README.md` and `v5/docs/METHOD.md` for the timing derivations, the
measured service ceilings and the exact scope.

## Notes

- The `.md` reports under `original/reports/` are deliberately excluded in
  `.git/info/exclude` and are never pushed.
- Everything below `original/results/` is excluded as well; the tracked PNG
  sets there were committed before the reorganization.
- The Tcl generations expect different argument lists and different metrics
  blocks. Do not mix their runners and scripts.
- `v4/` reports into `reportV4/`; `v5/` exports its report assets into a
  separate `reportV5/` drop zone and never touches the v4 project.
