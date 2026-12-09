# Generated simulation data

`runs/` contains raw per-run `ns.out` and sink traces and is ignored by Git.
The CSVs listed here are derived outputs from the effective-PHY-power
configuration used by the current report. Older `calibration/` and `sweep*`
files are retained for history and use a previous optical PHY-power
assumption; do not mix them with the current campaign.

## Current report campaign

| File | Contents |
|---|---|
| `calibration_effective/calibration_runs.csv` | Per-distance runs for the effective optical PHY launch parameter |
| `calibration_effective/calibration_summary.csv` | Simulated reach and PDR per water scenario and tested distance |
| `calibration_effective/calibration.csv` | Largest tested passing hop, scenario value and working-hop choice |
| `headline_load/headline_load_runs.csv` | 11 offered loads × two technologies × 10 seeds |
| `headline_load/headline_load_summary.csv` | Aggregate PDR/Wilson interval, goodput, mean delay, run-level p95 mean/CI, pooled p95 and energy |
| `headline_load/load_thresholds.csv` | Tested service ceilings and interpolated descriptive energy-per-bit crossing with its bracket |
| `headline_packet/headline_packet_runs.csv` | Five packet sizes × two technologies × five seeds |
| `headline_packet/headline_packet_summary.csv` | Packet-size means, run-level p95 mean/CI, pooled p95 and energy |
| `deployment/deployment.csv` | 500 m hop/modem plan per water class (uncapped; fleet size is a deployment cost, not a feasibility verdict) |

PDR has both aggregate packet-count estimates (`pdr`, Wilson bounds) and
seed-level variation (`pdr_seed_mean`, `pdr_seed_ci95`). Run-level p95 values
are summarized across seeds (`delay_p95_s_mean`, `delay_p95_s_ci95`); the
pooled p95 is descriptive and has no run-level confidence interval.

The load sweep varies the stopping time to target roughly 100 packets per seed
at low offered rates while keeping high-rate runs short. The packet-size sweep
holds the mean Poisson packet period at 10 s, so offered bit rate increases
with payload size.

The extinction coefficients are fixed, representative scenario inputs, not
measured depth-varying water profiles. The optical PHY launch parameter is
simulator-calibrated to the specified 50 m pure-sea range; it is distinct from
the 17 W electrical TX draw used in the energy post-processing.
