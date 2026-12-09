# Generated simulation data

`runs/` contains raw per-run `ns.out` and sink traces and is ignored by
Git. The CSVs listed here are derived outputs of the CSMA/ALOHA campaign
regenerated from this directory (`python3 simulation/run.py all`,
`... headline`). Nothing in this folder descends from the TDMA
generations: the MAC change alters every run, so old and new CSVs must
never be mixed.

## Current report campaign

| File | Contents |
|---|---|
| `calibration_effective/calibration_runs.csv` | Per-distance runs for the effective optical PHY launch parameter (unchanged PHY; same reach table as the TDMA generations) |
| `calibration_effective/calibration_summary.csv` | Simulated reach and PDR per water scenario and tested distance |
| `calibration_effective/calibration.csv` | Largest tested passing hop, scenario value and working-hop choice |
| `headline_load/headline_load_runs.csv` | 18 offered loads (200 bit/s ... 5 Mbit/s) x two technologies x 10 seeds |
| `headline_load/headline_load_summary.csv` | Aggregate PDR/Wilson interval, goodput, mean delay, run-level p95 mean/CI, pooled p95, energy and MAC diagnostics (backoff counts, ACK traffic) |
| `headline_load/load_thresholds.csv` | Tested service ceilings and interpolated descriptive energy-per-bit crossing with its bracket |
| `headline_packet/headline_packet_runs.csv` | Five packet sizes x two technologies x five seeds |
| `headline_packet/headline_packet_summary.csv` | Packet-size means, run-level p95 mean/CI, pooled p95 and energy |
| `deployment/deployment.csv` | 500 m hop/modem plan per water class (uncapped; fleet size is a deployment cost, not a feasibility verdict) |
| `single_link_summary.csv` | Single-hop optical loss markers used by the calibration figures |
| `sweep1..4/` | The four exploratory grids (distance/turbidity, offered load, hop count/pointing sway, packet size/distance) on the CSMA/ALOHA scenarios |

PDR has both aggregate packet-count estimates (`pdr`, Wilson bounds) and
seed-level variation (`pdr_seed_mean`, `pdr_seed_ci95`). Run-level p95
values are summarized across seeds (`delay_p95_s_mean`, `delay_p95_s_ci95`);
the pooled p95 is descriptive and has no run-level confidence interval.

The load sweep varies the stopping time to target roughly 100 packets per
seed at low offered rates while keeping high-rate runs short. The
packet-size sweep holds the mean Poisson packet period at 10 s, so offered
bit rate increases with payload size.

Every optical run records its CSMA/ALOHA configuration (`mac`, `ack_mode`,
`listen_time_s`, `ack_timeout_s`, `wait_costant_s`, `backoff_tuner`,
`max_tx_tries`) and its contention diagnostics (`total_backoff_times`,
`mean_backoff_s`, `tx_events`, `ack_tx_events`, `dropped_tx_events`,
`errored_rx_events`), so the "correct backoff" claim is checkable per run.
Acoustic runs record the NO-ACK mode (`mac = csma_aloha_noack`).

The extinction coefficients are fixed, representative scenario inputs, not
measured depth-varying water profiles. The optical PHY launch parameter is
simulator-calibrated to the specified 50 m pure-sea range; it is distinct
from the 17 W electrical TX draw used in the energy post-processing.
