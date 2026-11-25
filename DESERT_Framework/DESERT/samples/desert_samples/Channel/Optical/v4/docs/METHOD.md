# Method: 1D always-on acoustic vs multi-hop optical

This note fixes the notation and the simulation choices behind `v4/`.
It is deliberately short: the contribution is the apples-to-apples
comparison, not a new channel model.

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

with `d_work` the calibrated working hop (80% of the measured one-hop reach,
capped at 50 m). If `D/d_work > 50`, the hop is coarsened to `D/50` so that a
1 km coastal case still uses at most 50 relays. A chain with `N` water hops
uses exactly `2N` optical modems:

- 1 modem at the source,
- 2 modems at each of the `N-1` relay boxes (upstream receive head and
  downstream transmit head),
- 1 modem at the sink.

## 2. Physical-layer equations

### 2.1 Optical hop

The paper-level Beer-Lambert plus cone-spreading model is

```text
P_rx,opt = P_tx,opt * (A_rx / (Omega d^2)) * exp(-c(lambda) d)
Omega    = 2 pi (1 - cos(theta))
```

with `theta = 30 deg` (60 degree full cone) and `A_rx` the receiver aperture
area. `c(lambda) = a(lambda) + b(lambda)` is the extinction coefficient at
395 nm. The four profiles used here are

| Water | `c` (1/m) | `d_max` measured | `d_work` |
|---|---:|---:|---:|
| pure sea | 0.05 | 75 m | 50 m |
| clear ocean | 0.10 | 50 m | 40 m |
| coastal | 0.32 | 22 m | 17 m |
| turbid harbor | 1.64 | 6 m | 4 m |

`d_max` is the largest one-hop distance with `PDR >= 0.95` in the
`calibrate` stage (10 Mbit/s, 17 W, 15 dB threshold, 125 B packets). The
calibration table is in `data/calibration/calibration.csv`. The pure-sea
model reach is 75 m, but the study caps every working hop at the LUMA
datasheet maximum of 50 m; `d_work` is the smaller of 80% of `d_max` and
50 m.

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

TDMA is used in both arms so that neither side is penalized by a different
random-access behaviour. One payload packet is sent per slot; slot duration
is

```text
slot = 8 (Lp + CBR + UDP + IP headers) / bitrate
       + d / propagation_speed + guard
```

with a 1 ms guard. The optical relay uses one physical DESERT node with two
optical heads and one shared IP address; the relay hand-over is internal IP
forwarding and does not consume an extra water hop. This is the v3 dual-head
node model, reused here because it matches the `2N` hardware count.

Why not CSMA/ALOHA? The plain optical propagation model has no directional
head isolation. Two colocated heads active at the same time would interfere at
distance zero. TDMA time-separates receive and transmit at a relay, so the
simulation is conservative and does not claim a full-duplex or spatial-reuse
gain. The cost is that a 1 km / 20-hop chain saturates near 45 kbit/s even
though the configured PHY rate is 10 Mbit/s. This is reported as a model
result, not hidden.

## 4. Metrics

Let `S` be the number of CBR packets generated at the source, `R` the number
successfully received at the sink, `Lp` the application payload in bits,
`T_sim` the traffic window, and `M` the number of deployed modems.

```text
PDR          = R / S
G_E2E        = R Lp / T_sim
T_E2E,mean   = (1/R) sum_i (t_rx,i - t_tx,i)
T_E2E,p95    = 95th percentile of the same per-packet delays
E_tot        = sum_m [ P_tx,m t_tx,m + P_rx,m (T_sim - t_tx,m) ]
E_b          = E_tot / (R Lp)
```

The simulation uses `T_sim = sim_end_s` for energy (modems are powered from
`t = 0` until the MACs stop) and the CBR traffic window for goodput. `t_tx,m`
is the number of MAC transmissions by modem `m` multiplied by the packet
airtime. `P_tx` and `P_rx` are:

| | `P_tx` | `P_rx` |
|---|---:|---:|
| acoustic | 20 W | 0.4 W |
| optical | 17 W | 2 W |

The idle term is the `4N W` optical floor (2 W times `2N` modems), exactly the
quantity that dominates the low-load energy-per-bit result. For the acoustic
baseline it is only `0.8 W`.

## 5. Sweeps

1. **Distance x turbidity.** `D = 25, 50, 100, 200, 500, 1000 m`; four water
   profiles; 125 B; 200 bit/s offered. Optical cells with `N > 50` are marked
   infeasible rather than simulated.
2. **Offered load at 1 km, pure sea.** `100 bit/s ... 500 kbit/s`; 125 B;
   `N = 20` (40 optical modems); 2 seeds. The sweep stops at 500 kbit/s
   because the TDMA chain already saturates near 45 kbit/s; 5 Mbit/s offered
   over 20 s would also exceed the CBR module's 16-bit packet counter.
3. **Hop count x sway.** `D = 1 km`, `N = 20, 25, 30, 40, 50`; DESERT anchor
   at `sigma = 0`; geometric Monte Carlo for `sigma = 0 ... 20 deg`.
4. **Packet size x distance.** `Lp = 64, 125, 256, 512, 1024 B`;
   `D = 100, 500, 1000 m`; fixed 10 s CBR period so the comparison is at low
   load and serialization dominates.

All CBR arrivals are Poisson. Each case is run with a separate RNG substream.
The summary tables report the mean and a 95% confidence interval from the
replicate runs.

## 6. What is not modelled

- Real LUMA X-UV modulation/FEC/auto-gain and the real SubseaPulse SUM
  framing. Both are represented by their rate, power and geometry. The
  `Module/UW/UwModem/LumaXUV` driver is a real-time external-hardware
  interface, not a simulation channel; this study uses
  `Module/UW/OPTICAL/PHY` instead.
- Ambient-light LUTs, turbulence, fading, and independent misalignment in
  DESERT itself.
- Sleep/wake-up duty cycling. Every modem is on for the whole mission; the
  low-traffic boundary would move if `P_sleep << P_rx`.
- Battery capacity, DC/DC conversion, and thermal effects.
- Full-duplex optical relaying. The two heads are time-separated.
- Any routing or MAC discovery overhead; static routes are installed before
  the run.

## 7. Reproducing

```console
cd v4
python3 simulation/run.py all
python3 simulation/check.py
```

`run.py` uses `DESERT_buildCopy_LOCAL/bin/ns` located by walking up from the
sample directory. Raw per-run logs are under `data/<sweep>/runs/<case>/`;
derived CSVs are one level up.
