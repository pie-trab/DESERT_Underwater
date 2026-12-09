# Method: 1D always-on acoustic vs multi-hop optical

This note fixes the notation and the DESERT simulation choices behind the
fixed-distance acoustic/optical comparison. It is deliberately short: this
is a controlled class analysis, not a new channel model.

## 1. Scope and topology

A single horizontal transect of length `D <= 1000 m`:

```text
acoustic:  TX  ---- D ----  RX
optical:   source -> relay 1 -> ... -> relay N-1 -> sink
```

The acoustic baseline is always one hop and two modems. The optical chain is
equidistant with `N` water hops:

```text
N = ceil(D / d_work)
d = D / N
```

with `d_work` the simulator-calibrated working hop (80% of the largest
tested passing distance, capped at 50 m). The chain length is not
capped by a deployment budget: every water class gets a plan, and the
required fleet is reported as a deployment cost. The 1D scenario
scripts do have one construction limit — each physical node takes the
IP address `node_id + 1` in a single octet, so no chain can express
more than 254 water hops; in this study only turbid harbor at 1 km
(`N = 313`) crosses that line and is reported without being simulated.
A chain with `N` water hops uses exactly `2N` optical modems:

- 1 modem at the source,
- 2 modems at each of the `N-1` relay boxes (upstream receive head and
  downstream transmit head),
- 1 modem at the sink.

## 2. Physical-layer equations

### 2.1 Optical hop

The conceptual Beer-Lambert plus cone-spreading model is

```text
P_rx,opt = P_tx,opt * (A_rx / (Omega d^2)) * exp(-c(lambda) d)
Omega    = 2 pi (1 - cos(theta))
```

with `theta = 30 deg` (60 degree full cone) and `A_rx` the receiver aperture
area. `c(lambda) = a(lambda) + b(lambda)` is the extinction coefficient at
395 nm. The four fixed, representative comparison scenarios are

| Water scenario | `c` (1/m) | `d_max` simulated | `d_work` |
|---|---:|---:|---:|
| pure sea | 0.05 | 50 m | 40 m |
| clear ocean | 0.10 | 30 m | 24 m |
| coastal | 0.32 | 15 m | 12 m |
| turbid harbor | 1.64 | 4 m | 3.2 m |

`d_max` is the largest tested one-hop distance with `PDR >= 0.95` in the
`calibrate-effective` DESERT sweep (10 Mbit/s, effective PHY launch parameter
0.8, 15 dB threshold, 125 B packets, and the configured fixed photocurrent).
This is a simulator fit to the manufacturer's 50 m maximum-range
specification, not a field measurement or measured optical output power.
The manufacturer specifies 2--17 W transmitting electrical consumption;
the energy model uses 17 W as a conservative active-TX draw. The independent
effective PHY parameter is used only in the received-power link budget.
The working hop is 80% of the largest tested pass, capped at 50 m.
Coefficients `c` are representative values selected for the study; they are
not depth-varying measurements.

DESERT's stock `Module/UW/OPTICAL/Propagation` actually evaluates a
finite-aperture version of the same model:

```text
G = 2 A_rx cos(beta) /
    (pi d^2 (1 - cos(theta)) + 2 A_tx) * exp(-c d)
```

For a horizontal 1D line, `beta = 0`. The two forms differ only in the
geometric prefactor; both are monotone in `d` and exponential in `c`. The
simulation uses the DESERT form, and the paper can quote the simpler
`A_rx/(Omega d^2)` expression as the conceptual model.

### 2.2 Acoustic hop

The acoustic path uses the standard Thorp/Urick form:

```text
TL(dB) = k * 10 log10(D_km) + D_km * alpha(f)
```

with practical spreading `k = 1.5`, `f = 26 kHz`, and the DESERT underwater
propagation object adding the wind/shipping noise PSD. The acoustic PHY is
the standard DESERT BPSK threshold/PER model at 2.5 kbit/s. Propagation
delay is `D / 1500 m/s`.

### 2.3 Pointing sway

The stock optical propagation model has no independent angular input on a
horizontal line (it forces `beta = 0` when source and sink are at the same
depth). The sway panel is therefore a separate geometric layer:

```text
phi_i ~ N(0, sigma_phi^2)
P_out,hop = P(|phi_i| > 30 deg) = 2 Q(30 deg / sigma_phi)
P_out,E2E = 1 - (1 - P_out,hop)^N
```

This is the probability that a node's pointing error leaves the 60 degree
cone. It is conservative in the sense that it does not credit the link for
operating inside the cone; a real link would also lose margin as `cos(phi)`
falls. The DESERT anchor at `sigma = 0` confirms that the simulated chain is
lossless before sway is added.

## 3. DESERT stack

Both scenarios use the same upper layers:

| Layer | Acoustic | Optical |
|---|---|---|
| Application | `Module/UW/CBR` | `Module/UW/CBR` |
| Transport | `Module/UW/UDP` | `Module/UW/UDP` |
| Network | `Module/UW/StaticRouting` | `Module/UW/StaticRouting` |
| Link | `Module/UW/MLL` | `Module/UW/MLL` + `Module/UW/MULTI_DESTINATION` |
| MAC | `Module/UW/TDMA` | `Module/UW/TDMA` |
| PHY | `Module/UW/PHYSICAL` | `Module/UW/OPTICAL/PHY` |
| Channel | `Module/UnderwaterChannel` + `MPropagation/Underwater` | `Module/UW/Optical/Channel` + `Module/UW/OPTICAL/Propagation` |

Both arms use the same TDMA policy (one packet per slot and a 1 ms guard),
but their different PHY rates, airtimes, propagation delays and topologies
produce different frame schedules. This controls the access method; it does
not equalize resources. Slot duration is

```text
slot = 8 (Lp + CBR + UDP + IP headers) / bitrate
       + d / propagation_speed + guard
```

The optical relay uses one physical DESERT node with two optical heads and
one shared IP address; the relay hand-over is internal IP forwarding and
does not consume an extra water hop.

Why not CSMA/ALOHA? The plain optical propagation model has no directional
head isolation. Two colocated heads active at the same time would interfere at
distance zero. TDMA time-separates receive and transmit at a relay, so the
simulation is conservative and does not claim a full-duplex or spatial-reuse
gain. The 500 m / 13-hop chain takes every offered packet up to the 50 kbit/s
top of the tested grid; its one-packet-per-slot pipeline frames at 15.6 ms
and would saturate near 64 kbit/s, even though the configured PHY rate is
10 Mbit/s. This is a TDMA-pipeline bound, not the optical PHY limit.

## 4. Metrics

Let `S` be the number of CBR packets generated at the source, `R` the number
successfully received at the sink, `Lp` the application payload in bits,
`T_traffic` the source traffic interval, `T_power` the interval for which
modems remain powered, and `M` the number of deployed modems.

```text
PDR          = R / S
G_E2E        = R Lp / T_traffic
T_E2E,mean   = (1/R) sum_i (t_rx,i - t_tx,i)
T_E2E,p95    = 95th percentile of the same per-packet delays
E_tot        = sum_m [ P_tx,electrical,m t_tx,m
                       + P_rx/idle,m (T_power - t_tx,m) ]
E_b          = E_tot / (R Lp)
```

Goodput uses the CBR traffic interval, while energy uses `T_power = sim_end_s`
(modems are powered from `t = 0` until the MACs stop). `t_tx,m` is the number
of MAC transmissions by modem `m` multiplied by packet airtime. Electrical
power assumptions `P_tx,electrical` and `P_rx/idle` are:

| | `P_tx` | `P_rx` |
|---|---:|---:|
| acoustic | 20 W | 0.4 W |
| optical | 17 W (upper end of published 2--17 W TX consumption) | 2 W |

The idle term is the `4N W` optical floor (2 W times `2N` modems), exactly the
quantity that dominates the low-load energy-per-bit result. For the acoustic
baseline it is only `0.8 W`.

The 17 W electrical draw is not fed into the optical link budget. The
DESERT PHY instead uses an effective `P_tx,eff = 0.8` parameter calibrated
to the 50 m pure-sea reach in this threshold model. This fitted parameter
does not claim a measured optical radiated power.

## 5. Fixed-500 m headline campaign

The final report uses a narrower, statistically stronger campaign than the
four exploratory sweeps:

- `D = 500 m`, pure sea, `N = 13`, `d = 38.46 m`, `26` optical modems;
- offered loads `200 ... 50000 bit/s`, 125 B Poisson traffic, 10 seeds;
- packet sizes `64 ... 1024 B`, 10 s mean period, 5 seeds;
- aggregate PDR is computed from total packet counts, not as a mean of
  per-seed proportions;
- each run's p95 delay is summarized by its mean and 95% CI across seeds;
  the pooled p95 is retained as a secondary descriptive metric;
- low-load runs are extended to approximately 100 packets per seed.

The derived service measures are:

```text
R_PDR95      = largest tested offered load with aggregate PDR >= 0.95
R_delay1s    = R_PDR95 with mean run-level p95 delay <= 1 s
R_delay100ms = R_PDR95 with mean run-level p95 delay <= 100 ms
R_energy     = interpolated crossing of modeled energy/bit curves
```

`R_energy` is descriptive, not QoS-matched: acoustic PDR is already well
below 0.95 around the energy crossing. Do not use it alone as a technology
selection threshold.

The campaign writes `data/headline_load/`, `data/headline_packet/`, and
`data/deployment/`. `run.py report-figures` copies these small tables to the
report repository and draws the report-facing figures.

## 6. Sweeps

1. **Distance x turbidity.** `D = 25, 50, 100, 200, 500, 1000 m`; four water
   profiles; 125 B; 200 bit/s offered. Chains beyond the scenario's
   254-hop address space (turbid harbor at 1 km) are reported in the
   feasibility table rather than simulated.
2. **Offered load at 500 m, pure sea.** The report campaign tests
   `200 bit/s ... 50 kbit/s`, 125 B, with `N = 13` (26 optical modems) and
   10 seeds per point. The older 2-seed sweep2 now uses the same 500 m
   distance and remains historical; it must not be mixed with the
   effective-power headline results.
3. **Hop count x sway.** `D = 1 km`, `N = 20, 25, 30, 40, 50`; DESERT anchor
   at `sigma = 0`; geometric Monte Carlo for `sigma = 0 ... 20 deg`.
4. **Packet size x distance.** `Lp = 64, 125, 256, 512, 1024 B`;
   `D = 100, 500, 1000 m`; fixed 10 s CBR period so the comparison is at low
   load and serialization dominates.

All CBR arrivals are Poisson. Each case is run with a separate RNG substream.
Seed-level means and 95% confidence intervals are reported for continuous
metrics. PDR is reported as aggregate received/sent packets with a Wilson
interval; this interval treats packet outcomes as binomial and should be read
alongside seed variation. The delay tail is the mean of each run's p95 with
a 95% confidence interval across seeds; a pooled packet p95 is retained as
a descriptive secondary statistic.

## 7. What is not modelled

- Real LUMA X-UV modulation/FEC/auto-gain and the real SubseaPulse SUM
  framing. Both are represented by their rate, power and geometry. The
  `Module/UW/UwModem/LumaXUV` driver is a real-time external-hardware
  interface, not a simulation channel; this study uses
  `Module/UW/OPTICAL/PHY` instead.
- Time-varying or depth-dependent ambient-light profiles, turbulence, fading,
  and independent misalignment in DESERT itself. A fixed ambient photocurrent
  is configured.
- Sleep/wake-up duty cycling. Every modem is on for the whole mission; the
  low-traffic boundary would move if `P_sleep << P_rx`.
- Battery capacity, DC/DC conversion, and thermal effects.
- Full-duplex optical relaying. The two heads are time-separated.
- Any routing or MAC discovery overhead; static routes are installed before
  the run.

## 8. Reproducing

```console
cd <optical sample directory>
python3 simulation/run.py calibrate-effective
python3 simulation/run.py headline        # fixed-500 m report campaign
python3 simulation/run.py report-figures  # copy report data and draw figures
python3 simulation/check.py

# Optional: regenerate the exploratory grids with the current power model.
python3 simulation/run.py all

# Optional: one simulation from simulation/presets.yaml (needs PyYAML).
python3 simulation/run.py quick optical-500m

# Optional: one raw scenario run; every TCL parameter is listed in the script.
./simulation/run_sim.sh
```

Use the Python environment that provides `numpy`, `pandas` and `matplotlib`
(for example `/tmp/opencode/venv/bin/python`); `run.py quick` also needs
`pyyaml`.

`run.py` uses `DESERT_buildCopy_LOCAL/bin/ns` located by walking up from the
sample directory. Raw per-run logs are under `data/<sweep>/runs/<case>/`;
derived CSVs are one level up.
