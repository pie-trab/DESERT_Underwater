# Always-on underwater acoustic versus multi-hop optical study

This DESERT Underwater sample models a horizontal source--sink transect of up
to 1 km using one direct acoustic hop and an `N`-hop optical relay chain.
Each optical relay box has separate upstream receive and downstream transmit
heads, giving `2N` optical modems for `N` water hops. The chain length is
uncapped: every water class gets a plan, and the required fleet is reported
as a deployment cost.

The focused class report is in the adjacent report project. Its question is:

> At a fixed 500 m distance, which trade-offs arise between direct acoustic
> communication and an always-on optical relay chain?

## Reproduce the report campaign

Use a Python environment with NumPy, pandas and Matplotlib. From this
sample directory:

```console
python3 simulation/run.py calibrate-effective
python3 simulation/run.py headline
python3 simulation/run.py report-figures
python3 simulation/check.py
```

`calibrate-effective` sweeps the DESERT optical threshold model. It fits the
effective PHY link-budget parameter so that the largest tested passing hop in
the pure-sea scenario is 50 m, matching the modem's headline range
specification. This is a simulator calibration, not a field measurement or a
measurement of optical launch power.

The report campaign uses a fixed 500 m pure-sea link: 11 offered loads with
10 seeds each, five packet sizes with five seeds each, and an analytic
uncapped water-class deployment plan. The report-figure stage copies the
derived CSVs and five figures into the report project.

The runner locates `DESERT_buildCopy_LOCAL/bin/ns` by walking up from this
sample and configures `PATH` and `LD_LIBRARY_PATH`; sourcing the DESERT
environment is not required.

## Quick single runs

`simulation/presets.yaml` lists ready-made single simulations in plain form:
one entry per run with its distance, water class, packet size, traffic
period, stop time and seed. Change the numbers in that file, then from this
sample directory run:

```console
python3 simulation/run.py quick                 # list the presets
python3 simulation/run.py quick optical-500m    # run one preset
python3 simulation/run.py quick optical-500m distance_m=1000 seed=3
```

`key=value` arguments after the preset name override its values for that run
only. Each run prints its resolved parameters (including the planned hop
count) and its results, and writes `quick_runs.csv` plus the raw `ns` output
under `data/quick/<preset>/`. These scratch outputs are ignored by Git. Each
configuration gets its own raw run folder, which is replaced when that same
configuration is run again; `quick_runs.csv` always describes the latest
run. `run.py quick` needs PyYAML in the Python environment; the other
commands do not.

`simulation/run_sim.sh` is the raw-scenario counterpart for the optical
chain: a plain bash list of every `optical_line.tcl` parameter (traffic,
topology, water, optical PHY and TDMA) with one comment per value. Edit the
values and run the script, or append one-off `key=value` arguments to the
call; `optical_line.tcl` accepts the same `key=value` overrides directly.
Each run and its full `ns` output are kept under `data/manual/runs/`,
ignored by Git.

## Power and channel assumptions

Hydromea's current LUMA X-UV specification lists 395 nm, 10 Mbit/s, a 60°
beam cone, 2 W receive consumption and 2–17 W electrical transmit
consumption. The energy post-processing uses 17 W as a conservative,
upper-end active transmit draw and 2 W for receive/idle.

DESERT's optical `TxPower_` feeds the propagation/link-budget calculation.
It must therefore be kept separate from electrical consumption. This study
uses an effective PHY parameter of 0.8 W to match the 50 m pure-sea pass in
the configured threshold model. It is a fitted simulation parameter, not a
claim that the modem emits 0.8 W optically.

The four extinction coefficients (`c = 0.05, 0.10, 0.32, 1.64 1/m`) are
fixed representative scenario inputs, not measured water profiles. At the
500 m report distance, the uncapped planner produces:

| Water scenario | Simulated `d_max` | Working hop | Hops needed | Optical modems |
|---|---:|---:|---:|---:|
| Pure sea (`c = 0.05`) | 50 m | 40 m | 13 | 26 |
| Clear ocean (`c = 0.10`) | 30 m | 24 m | 21 | 42 |
| Coastal (`c = 0.32`) | 15 m | 12 m | 42 | 84 |
| Turbid harbor (`c = 1.64`) | 4 m | 3.2 m | 157 | 314 |

No hop-count budget caps these plans; the modem count is the deployment
cost. The one construction limit is the 1D scenario itself: nodes are
addressed as `node_id + 1` in a single IP octet, so chains beyond 254 water
hops cannot be expressed. At 500 m every class fits (the largest plan is
157 hops); only turbid harbor at the exploratory grid's 1 km point
(`N = 313`) crosses the line and is reported without being simulated.

## Headline campaign results

At 500 m, the direct acoustic link and pure-sea optical chain have these
simulated service ceilings:

| Measure | Acoustic | Optical |
|---|---:|---:|
| Highest tested offered load with PDR ≥ 0.95 | 500 bit/s | 50 kbit/s (top of grid) |
| Highest tested load with PDR ≥ 0.95 and mean run-level p95 ≤ 1 s | Not met | 50 kbit/s |
| Highest tested load with PDR ≥ 0.95 and mean run-level p95 ≤ 100 ms | Not met | 30 kbit/s |
| Maximum tested goodput | 854 bit/s | 49.9 kbit/s |
| Modems / always-on idle floor | 2 / 0.8 W | 26 / 52 W |

At 200 bit/s, simulated mean run-level p95 delay is about 2.63 s for
acoustic and 28 ms for optical. Energy per delivered bit is about 13.0 mJ
for acoustic and 269 mJ for optical, reflecting optical's much larger
always-on floor.

The energy-per-delivered-bit curves cross at an interpolated offered load
around 5.6 kbit/s, between the tested 5 and 8 kbit/s points. This is only a
descriptive crossing: acoustic PDR is already 17.5% at 5 kbit/s and 10.7% at
8 kbit/s. It is not a same-QoS energy crossover or a standalone
technology-selection threshold. The optical chain takes every offered packet
up to the 50 kbit/s grid top; its one-packet-per-slot TDMA pipeline over 13
hops would saturate near 64 kbit/s, not the 10 Mbit/s PHY.

The packet-size campaign fixes a 10 s mean Poisson packet period, so bit rate
increases with payload size. At 1024 B, acoustic mean delay is about 11.6 s
and mean run-level p95 is 27.8 s; optical mean delay is about 35 ms and mean
run-level p95 is 46 ms. These class labels are illustrative packet sizes,
not captured application traces.

## Data and figures

Current report outputs are under the report project:

- `data/headline_load/`: per-run counters, cell summaries and service / energy
  crossing thresholds;
- `data/headline_packet/`: per-run counters and payload-size summaries;
- `data/deployment/`: water-specific hop and modem plans;
- `figures/`: topology, load, energy, packet-size and deployment figures.

`data/calibration_effective/` contains the reach sweep and its summary. Raw
per-run logs are ignored by Git. `sweep1` and `sweep2` have been regenerated
with the uncapped planner (sweep2 at the 500 m report distance); the older
`data/calibration/` output and sweeps 3–4 predate the effective-power
correction — regenerate them with `python3 simulation/run.py all` before
using those exploratory plots or combining their CSVs with the headline
campaign.

## Model limitations

- The optical PHY is a deterministic BPSK threshold model, not a bit-exact
  LUMA emulator. It omits fading, turbulence, pointing error and time-varying
  ambient light; a fixed ambient photocurrent is configured.
- Extinction coefficients are fixed representative scenarios, not measured
  or depth-varying water profiles.
- Energy is analytical post-processing of MAC TX counts, airtime and assumed
  electrical TX/RX draws. It is not a DESERT energy simulation or measured
  modem current; sleep, battery, conversion and thermal effects are excluded.
- Both arms use TDMA, but the different PHY rates, airtimes and topologies
  produce different frame schedules. This is a comparison under a shared
  access policy, not equal resource use or a universal technology ranking.
- Optical relay heads are time-separated; no full-duplex or spatial-reuse
  gain is claimed. The chain length is uncapped; the one limit left is
  constructive — the 1D scenarios address nodes in a single IP octet, so
  chains beyond 254 water hops cannot be expressed.

For equations and protocol details, see `docs/METHOD.md`.
