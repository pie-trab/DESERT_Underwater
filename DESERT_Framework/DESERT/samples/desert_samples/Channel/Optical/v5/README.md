# Always-on underwater acoustic versus multi-hop optical study, CSMA/ALOHA edition

This DESERT Underwater sample is the fifth generation of the horizontal
source--sink transect study. It answers the question the TDMA generations
could not:

> The one-packet-per-slot TDMA pipeline of the earlier generations capped
> the 500 m optical relay chain near 64 kbit/s even though the PHY runs at
> 10 Mbit/s. How much of that ceiling was the schedule — and what does the
> chain deliver when the MAC is CSMA/ALOHA with contention timings scaled
> to the optical channel's microseconds?

Both arms of the comparison leave TDMA behind:

- **Optical chain.** Every dual-head relay runs `Module/UW/CSMA_ALOHA` in
  ACK mode with a random listen window, MAC acknowledgements and an
  exponential backoff. All protocol timings (listen window, ACK wait,
  wait margin, backoff scale) are derived from the packet airtime and the
  one-hop propagation delay inside the scenario — never from DESERT's
  stock defaults, which are acoustic-scale (0.5 s listen, 5 s ACK wait)
  and bury the optical PHY under seconds of invented delay.
- **Acoustic baseline.** Rebuilt on the layout of DESERT's
  `PHY/test_uwmodamodem.tcl` sample: a simple CBR over UDP/StaticRouting/
  IP/MLL, a `CSMA_ALOHA` MAC in the sample's own NO-ACK mode, and the
  simulated SUM-class BPSK PHY. One transmitter, no acknowledgements, a
  nominal listen: the arm's ceiling is its PHY serialization rate
  (~2.2 kbit/s at 125 B), and its delay is serialization + propagation
  (~0.75 s over 500 m), both markedly better than its old TDMA frame
  schedule.

## Reproduce the report campaign

Use a Python environment with NumPy, pandas and Matplotlib. From this
sample directory:

```console
python3 simulation/run.py calibrate-effective
python3 simulation/run.py headline
python3 simulation/run.py report-figures
python3 simulation/check.py
```

`calibrate-effective` sweeps the DESERT optical threshold model exactly as
in the TDMA generation (the PHY is untouched); the largest passing pure-sea
hop is still 50 m, matching the modem's headline range specification. This
is a simulator calibration, not a field measurement.

The report campaign uses a fixed 500 m pure-sea link: 18 offered loads
(200 bit/s ... 5 Mbit/s — the old grid extended by a decade and a half to
bracket the new CSMA saturation knee) with 10 seeds each, five packet sizes
with five seeds each, and an analytic uncapped water-class deployment plan.
The report-figure stage copies the derived CSVs and figures into a fresh
`reportV5/` drop zone next to the outer report project; the `reportV4`
project of the TDMA generation is never touched.

The runner locates `DESERT_buildCopy_LOCAL/bin/ns` by walking up from this
sample and configures `PATH` and `LD_LIBRARY_PATH`; sourcing the DESERT
environment is not required.

## Quick single runs

`simulation/presets.yaml` lists ready-made single simulations in plain form:
one entry per run with its distance, water class, packet size, traffic
period, stop time, seed and, for optical, the CSMA/ALOHA mode and any
explicit timing overrides. Change the numbers in that file, then from this
sample directory run:

```console
python3 simulation/run.py quick                       # list the presets
python3 simulation/run.py quick optical-500m          # run one preset
python3 simulation/run.py quick optical-500m distance_m=1000 seed=3
python3 simulation/run.py quick optical-aloha-stock-timing
```

The last preset is the study's one-line justification: it pins DESERT's
stock acoustic-scale CSMA timings (0.5 s listen, 5 s ACK wait, tuner 1) on
the same 13-hop chain, and the mean delay moves from ~3 ms to ~4.8 s with
identical delivery — the delay the derived timings remove. The
`optical-noack` preset shows the pure-ALOHA mode (no ACK, no backoff, no
retransmission); the `optical-saturation` preset drives the chain past its
service knee.

`key=value` arguments after the preset name override its values for that
run only. Each run prints its resolved parameters and its results, and
writes `quick_runs.csv` plus the raw `ns` output under
`data/quick/<preset>/`. These scratch outputs are ignored by Git.
`run.py quick` needs PyYAML in the Python environment; the other commands
do not.

`simulation/run_sim.sh` is the raw-scenario counterpart for the optical
chain: a plain bash list of every `optical_line.tcl` parameter with one
comment per value, including the CSMA/ALOHA block whose four derived
timings stay empty (set them to pin). `simulation/manual/run_simulation.sh`
is the same for both scenarios in manual, readable form. Each run and its
full `ns` output are kept under `data/manual/runs/`, ignored by Git.

## Power and channel assumptions

Hydromea's current LUMA X-UV specification lists 395 nm, 10 Mbit/s, a 60°
beam cone, 2 W receive consumption and 2–17 W electrical transmit
consumption. The energy post-processing uses 17 W as a conservative,
upper-end active transmit draw (DATA and ACK airtime both) and 2 W for
receive/idle.

DESERT's optical `TxPower_` feeds the propagation/link-budget calculation
and stays separate from electrical consumption. This study keeps the
fitted effective PHY parameter of 0.8 W that reproduces the 50 m pure-sea
pass in the configured threshold model. The four extinction coefficients
(`c = 0.05, 0.10, 0.32, 1.64 1/m`) and the 500 m deployment plan are
unchanged from the TDMA generation:

| Water scenario | Simulated `d_max` | Working hop | Hops needed | Optical modems |
|---|---:|---:|---:|---:|
| Pure sea (`c = 0.05`) | 50 m | 40 m | 13 | 26 |
| Clear ocean (`c = 0.10`) | 30 m | 24 m | 21 | 42 |
| Coastal (`c = 0.32`) | 15 m | 12 m | 42 | 84 |
| Turbid harbor (`c = 1.64`) | 4 m | 3.2 m | 157 | 314 |

## Headline campaign results

<!-- RESULTS -->

## Data and figures

Current campaign outputs live under this sample:

- `data/calibration_effective/`: reach sweep and summary (PHY unchanged,
  same 50 m pure-sea calibration as the TDMA generation);
- `data/headline_load/`: per-run counters, cell summaries and service /
  energy crossing thresholds over the extended 18-point load grid;
- `data/headline_packet/`: per-run counters and payload-size summaries;
- `data/deployment/`: water-specific hop and modem plans;
- `data/sweep1..4/`: the four exploratory grids, regenerated on the
  CSMA/ALOHA scenarios;
- `figures/`: the six exploratory PNGs.

Report-facing data extracts and single-panel figures are exported to
`reportV5/data/` and `reportV5/figures/` (created on demand by
`run.py report-figures`). Raw per-run logs are ignored by Git.

## Model limitations

- The optical PHY is a deterministic BPSK threshold model with BINARY
  interference: any concurrent received power, even a far-below-threshold
  far-field signal, corrupts an ongoing reception. The chain is therefore
  a single collision domain and the measured saturation (~0.72 Mbit/s
  delivered) is the ALOHA-efficiency ceiling of that model — a
  conservative floor for CSMA/ALOHA, one order of magnitude above the
  64 kbit/s TDMA pipeline bound it replaces. A SINR-graded PHY would
  allow spatial reuse beyond this study's scope.
- The MAC timings are derived from airtime and propagation, not measured
  modem firmware constants; the derivation and its rationale are in
  `docs/METHOD.md`.
- Extinction coefficients are fixed representative scenarios, not measured
  or depth-varying water profiles.
- Energy is analytical post-processing of MAC TX counts (DATA and ACK),
  airtime and assumed electrical TX/RX draws. It is not a DESERT energy
  simulation; sleep, battery, conversion and thermal effects are excluded.
- The acoustic arm follows the `test_uwmodamodem.tcl` stack layout but
  omits the real-time MODA interface and its UW/AL packers (64-byte frame
  splitting of the real SuM modem): in pure simulation they only add
  serialization overhead, contradicting the "best and simple" baseline
  directive. Both arms are modeled by rate, power and geometry.
- Optical relay heads may overlap in time; every overlap costs a
  corrupted reception recovered by retry. No full-duplex or
  spatial-reuse gain is claimed.
- The 1D construction limit is unchanged: nodes are addressed as
  `node_id + 1` in a single IP octet, so chains beyond 254 water hops
  cannot be expressed (turbid harbor at 1 km is reported, not simulated).

For equations, protocol details and the timing derivations, see
`docs/METHOD.md`.
