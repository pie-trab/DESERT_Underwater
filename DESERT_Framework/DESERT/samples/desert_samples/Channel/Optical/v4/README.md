# v4: 1D always-on acoustic vs multi-hop optical

This is a small, self-contained DESERT Underwater study for a **strictly 1D
horizontal line up to 1 km**:

- one **SubseaPulse SUM-class acoustic hop** with two always-on modems, and
- an **N-hop LUMA X-UV-class optical chain** with `N = ceil(D/d)`, `d <= 50 m`,
  and exactly `2N` always-on optical modems (one at the source, two
  back-to-back at every relay, one at the sink).

The study answers four practical questions: how far each link reaches in
different water types, where the optical chain's `4N W` (2 W per modem)
always-on idle floor is amortized by its higher rate, how pointing sway
accumulates over hops, and how packet size changes serialization latency.
Everything is driven by the stock DESERT modules; no framework changes are
needed.

## Quick start

From this directory:

```console
python3 simulation/run.py all          # calibration + 4 sweeps + figures
python3 simulation/run.py figures      # rebuild images only
python3 simulation/check.py            # validate data and figures
```

Individual stages:

```console
python3 simulation/run.py calibrate
python3 simulation/run.py sweep1
python3 simulation/run.py sweep2
python3 simulation/run.py sweep3
python3 simulation/run.py sweep4
```

`run.py` finds `DESERT_buildCopy_LOCAL/bin/ns` by walking up from this folder
and sets `PATH`/`LD_LIBRARY_PATH` itself, so sourcing `environment` is not
required. A full run takes about 30 s on the reference machine.

## Images

The images are in [`figures/`](figures/):

| Image | Result |
|---|---|
| [`01_distance_turbidity.png`](figures/01_distance_turbidity.png) | PDR, goodput, mean delay and energy per bit vs `D` for pure sea, clear ocean, coastal and turbid harbor. Turbid-harbor cells with `N > 50` are marked as not simulated. |
| [`02_hardware_scaling.png`](figures/02_hardware_scaling.png) | `2N` deployed optical modems vs 2 acoustic modems, plus the relay density required at 1 km. |
| [`06_single_link_loss_pdr.png`](figures/06_single_link_loss_pdr.png) | Single-hop optical loss with measured pass/fail markers, plus the measured PDR threshold map; stars mark `d_work`, circles mark `d_max`. |
| [`03_load_energy.png`](figures/03_load_energy.png) | Offered load vs delivered rate, PDR, tail delay and energy per delivered bit; the optical always-on idle floor is shown separately. |
| [`04_sway_outage.png`](figures/04_sway_outage.png) | Cumulative end-to-end outage from Gaussian per-node sway: `1 - (1 - P_out,hop)^N`. The DESERT anchor at `sigma = 0` is lossless; the sway curve is a geometric model because DESERT cannot inject angular sway into the stock optical channel. |
| [`05_packet_size_latency.png`](figures/05_packet_size_latency.png) | Acoustic serialization vs optical per-hop store-and-forward delay for `Lp = 64 ... 1024 B`. |

## Headline numbers

At `D = 1 km`, low offered load (~200 bit/s), and 17 W optical / 20 W
acoustic transmit power:

| Link | Modems | N | PDR | Mean delay | Energy/bit |
|---|---:|---:|---:|---:|---:|
| acoustic | 2 | 1 | 100% | 1.72 s | 14.2 mJ/bit |
| optical, pure sea (`c = 0.05`) | 40 | 20 | 100% | 30.8 ms | 327 mJ/bit |
| optical, clear ocean (`c = 0.10`) | 50 | 25 | 100% | 40.9 ms | 410 mJ/bit |
| optical, coastal (`c = 0.32`) | 100 | 50 | 100% | 86.9 ms | 850 mJ/bit |
| optical, turbid harbor (`c = 1.64`) | not feasible | >50 | - | - | - |

The low-load row is dominated by the always-on idle draw. In the load sweep
at 1 km pure sea, the optical chain delivers about **45 kbit/s** and the
acoustic link about **0.65 kbit/s**. Their energy-per-bit curves cross at
about **8 kbit/s**: below that, the 80 W optical idle floor is too expensive;
above it, the optical chain wins. At `Lp = 1024 B`, the 1 km acoustic mean
delay is **11.1 s** (p95 20.3 s) against **52 ms** (p95 66 ms) for the
20-hop optical chain.

A compact decision view from these runs:

| Regime | Best architecture | Reason |
|---|---|---|
| low-rate telemetry, `< ~8 kbit/s` | acoustic | 2 modems, 0.8 W idle floor |
| `~8 ... 45 kbit/s`, pure/clear water | optical, `N = 20 ... 25` | lower energy/bit and 30-40 ms delay; 80-100 W idle |
| `~8 ... 45 kbit/s`, coastal water | optical only if the 50-relay / 100-modem budget is acceptable | 200 W idle; acoustic still works at low rate |
| turbid harbor at 1 km | acoustic | optical would need `N > 50` at `d_work = 4 m` |
| low-latency control/imaging up to a few tens of kbit/s | optical in clear water | 30-90 ms vs roughly 1.7 s acoustic flight/serialization |

The 45 kbit/s optical ceiling is the TDMA one-packet-per-slot pipeline, not
the 10 Mbit/s PHY. The paper should state that distinction explicitly; a
different pipeline MAC or shorter chain would be required to approach the
LUMA PHY rate.

## Parameters

| Parameter | Acoustic | Optical |
|---|---|---|
| Carrier | 26 kHz, 16 kHz bandwidth | 395 nm, 10 Mbit/s |
| PHY rate | 2.5 kbit/s | 10 Mbit/s |
| Transmit power | 180 dB re 1 uPa @ 1 m; 20 W electrical | 17 W |
| Receive/idle power | 0.4 W per modem | 2 W per modem |
| Beam | omnidirectional | 60 degree full cone (+/-30 degrees) |
| MAC | TDMA, one packet/slot, 1 ms guard | TDMA, one packet/slot, 1 ms guard |
| Transport / network | UW/UDP, UW/StaticRouting | UW/UDP, UW/StaticRouting |
| Application | UW/CBR, Poisson | UW/CBR, Poisson |

`d_max` is measured by `calibrate` with a one-hop optical run and `PDR >=
95%`: 75 m pure sea, 50 m clear ocean, 22 m coastal, 6 m turbid harbor. The
working hop is a conservative 80% of that, capped at the LUMA datasheet
maximum of 50 m, so every reported hop is at most 50 m. (Pure sea reaches
75 m in the model, but the study deliberately does not exceed the hardware
range.) If the resulting `N` would exceed 50, the hop is coarsened to `D/50`
(still below `d_max`), so the paper's 1 km worst case uses at most 50 relays
/ 100 optical modems.

## Formulas used

The paper-ready equations and the exact DESERT variants are in
[`docs/METHOD.md`](docs/METHOD.md). The short version:

```text
N = ceil(D / d_work),  d = D / N,  modems = 2N

P_rx,opt = P_tx * (A_rx / (Omega d^2)) * exp(-c d)
Omega = 2 pi (1 - cos(theta)),  theta = 30 deg

TL_ac = k * 10 log10(D_km) + D_km * alpha(f),  k = 1.5

PDR = N_rx / N_tx
G_E2E = N_rx * Lp / T_sim
T_E2E = (1/N_rx) sum (t_rx,i - t_tx,i)
E_tot = sum_m [P_tx,m t_tx,m + P_rx,m (T_sim - t_tx,m)]
E_b = E_tot / (N_rx * Lp)
P_out,E2E = 1 - (1 - P_out,hop)^N
```

For the sway panel, `P_out,hop = 2 Q(30 deg / sigma)` with `Q` the Gaussian
tail probability; this is the probability that a zero-mean Gaussian pointing
error leaves the 60 degree cone.

## What DESERT can and cannot measure

**Measured from DESERT traces/counters**

- End-to-end PDR and goodput at the sink (`UW/CBR` counters).
- Mean and standard deviation delay (CBR), and p95 delay from the per-packet
  `tracefile_sink.txt` written by the CBR module.
- Per-hop PDR from MAC TX/RX counters.
- Deployed modem count `2N` and water-hop count.
- TX event counts and per-modem transmit time, which are converted to energy
  with the configured power table.

**Not native to this setup**

- **Angular sway / pointing loss.** The stock fixed-c optical propagation
  model has no per-node orientation input on a horizontal line; it forces
  `beta = 0` when source and sink share a depth. The optional beam-pattern PHY
  uses beam LUTs and a max-range gate, not a 60 degree LUMA beam. Sweep 3 is
  therefore an explicit geometric Monte Carlo, anchored to the lossless
  DESERT run at `sigma = 0`. It is not a DESERT trace.
- **Energy in joules.** DESERT has no energy accounting module. `core.py`
  applies the paper's state-based formula to the MAC TX counts and packet
  airtime; it is an analytical post-processing step, not a measured current.
- **Sleep/wake-up duty cycling.** All modems are powered for the whole run
  (`P_sleep = P_rx`). The study is deliberately always-on; adding sleep would
  change the low-traffic boundary.
- **The real LUMA X-UV PHY.** DESERT also ships
  `Module/UW/UwModem/LumaXUV`, but that is a real-time driver for an external
  modem, not a pure-simulation channel. This study uses the simulation
  `Module/UW/OPTICAL/PHY`, a BPSK threshold model. The 10 Mbit/s rate, 17 W
  TX and 2 W RX are configured hardware anchors, not a bit-exact modem
  emulation. FEC, auto-gain, ambient-light LUTs and turbulence are not
  modelled.
- **Full-duplex directional reuse.** The plain optical model has no
  head-direction isolation, so the two heads of a relay are time-separated by
  TDMA. This is conservative and is why the 1 km / 20-hop optical chain
  saturates near 45 kbit/s rather than at the 10 Mbit/s PHY rate. TDMA was
  chosen over CSMA/ALOHA because colocated heads would otherwise self-
  interfere at distance zero.
- **Arbitrary 5 Mbit/s offered load.** The sweep includes 500 kbit/s offered
  load to show saturation, but the delivered rate is limited by the
  one-packet-per-slot pipeline, not by the optical PHY. A 5 Mbit/s offered
  run over 20 s would also exceed the CBR module's 16-bit packet counter.

## Layout

```text
v4/
├── simulation/
│   ├── run.py                 single entry point
│   ├── core.py                launch ns, parse counters, compute metrics
│   ├── design.py              hardware and water-profile constants
│   ├── sweeps.py              calibration and the four sweeps
│   ├── figures.py             the six PNGs
│   ├── check.py               dataset and figure validation
│   └── scenarios/
│       ├── acoustic_line.tcl  two-modem single hop
│       └── optical_line.tcl   N-hop dual-head optical chain
├── data/                      generated CSV data (raw ns logs ignored)
├── figures/                   generated PNG figures
├── docs/METHOD.md             equations, stack, limitations
└── README.md
```

`data/raw/` is generated by the runs and is intentionally not part of the
deliverable. The derived CSVs in `data/` are small and can be committed.
`data/parameters.csv` collects the hardware table and
`data/decision_table.csv` the architecture recommendation. The repository
ignores `*.csv` globally, so use `git add -f` for the derived tables.
