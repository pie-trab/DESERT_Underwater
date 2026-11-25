# Generated data

The files are written by `simulation/run.py`. `raw/` is git-ignored and
contains one folder per ns run (`ns.out`, CBR `tracefile_sink.txt`).

| File | Contents |
|---|---|
| `calibration/calibration.csv` | measured one-hop reach vs water type |
| `calibration/calibration_runs.csv` | one row per calibration run |
| `sweep1/sweep1_runs.csv` | per-seed distance/turbidity runs |
| `sweep1/sweep1_summary.csv` | mean and 95% CI per cell |
| `sweep1/sweep1_feasibility.csv` | `N`, `2N` and the `N <= 50` feasibility mask |
| `sweep2/sweep2_summary.csv` | load sweep at 1 km, pure sea |
| `sweep3/sweep3_anchor.csv` | DESERT optical chains at `sigma = 0` |
| `sweep3/sweep3_sway_curves.csv` | geometric sway outage curves |
| `sweep4/sweep4_summary.csv` | packet-size x distance results |
| `single_link_summary.csv` | `d_max`, `d_work`, and optical loss/PDR at those distances |
| `parameters.csv` | hardware and stack parameter table |
| `decision_table.csv` | the compact architecture decision table |

Columns follow `core.summarize`: each metric has `_mean` and `_ci95`, and the
raw runs carry the per-seed counters, per-hop PDR, TX events, airtime,
powered time and energy breakdown.
