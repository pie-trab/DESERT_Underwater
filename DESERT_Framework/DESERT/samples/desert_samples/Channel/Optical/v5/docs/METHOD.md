# Method: 1D always-on acoustic vs multi-hop optical, CSMA/ALOHA edition

This note fixes the notation and the DESERT simulation choices behind the
fixed-distance acoustic/optical comparison. It is the successor of the
TDMA-generation method: the topology, water model, optical PHY and energy
accounting carry over unchanged, while the medium access control of both
arms moves from a TDMA frame grid to DESERT's `Module/UW/CSMA_ALOHA` with
timings derived from the optical channel's own microseconds. The purpose
of the change is the study's headline question:

> How much of the optical chain's rate ceiling was the TDMA schedule, and
> how much is the channel?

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
capped by a deployment budget: every water class gets a plan, and
the required fleet is reported as a deployment cost. The 1D scenario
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
The MAC change does not touch the PHY, and the calibration sweep reproduces
the TDMA generation's reach table exactly (measured on the CSMA/ALOHA
scenario: 50 m passes, 60 m fails, pure sea).

DESERT's stock `Module/UW/OPTICAL/Propagation` evaluates the
finite-aperture form

```text
G = 2 A_rx cos(beta) /
    (pi d^2 (1 - cos(theta)) + 2 A_tx) * exp(-c d)
```

and the PHY is a threshold BPSK model. Two model facts dominate the MAC
behaviour of this study:

1. **Binary interference.** `UwOpticalPhy::endRx` marks a reception erroneous
   whenever the interference engine reports ANY concurrent received power,
   even microwatts from a ten-hop-distant transmitter. There is no SINR
   margin: any time overlap anywhere in the chain corrupts both
   receptions.
2. **The channel is one shared broadcast medium.** Every modem's PHY hears
   every transmission; carrier sensing only helps against interferers
   strong enough to be *synced onto* (locally). Weak far-field
   transmissions corrupt receptions without ever being sensed.

Together these make the whole relay chain a single collision domain: the
chain-wide concurrency that TDMA enforced by construction is now enforced
by collisions, and the CSMA backoff is what recovers them.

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
horizontal line. The sway panel is therefore the separate geometric layer
of the TDMA generation, unchanged:

```text
phi_i ~ N(0, sigma_phi^2)
P_out,hop = P(|phi_i| > 30 deg) = 2 Q(30 deg / sigma_phi)
P_out,E2E = 1 - (1 - P_out,hop)^N
```

## 3. DESERT stack and the CSMA/ALOHA timings

Both scenarios keep the upper layers of the earlier generations and replace
the MAC:

| Layer | Acoustic | Optical |
|---|---|---|
| Application | `Module/UW/CBR` | `Module/UW/CBR` |
| Transport | `Module/UW/UDP` | `Module/UW/UDP` |
| Network | `Module/UW/StaticRouting` | `Module/UW/StaticRouting` |
| Link | `Module/UW/MLL` | `Module/UW/MLL` + `Module/UW/MULTI_DESTINATION` |
| MAC | `Module/UW/CSMA_ALOHA`, NO-ACK | `Module/UW/CSMA_ALOHA`, ACK + backoff |
| PHY | `Module/UW/PHYSICAL` | `Module/UW/OPTICAL/PHY` |
| Channel | `Module/UnderwaterChannel` + `MPropagation/Underwater` | `Module/UW/Optical/Channel` + `Module/UW/OPTICAL/Propagation` |

### 3.1 Acoustic baseline: best and simplest

The acoustic arm follows the layout of DESERT's `PHY/test_uwmodamodem.tcl`
sample — application, UDP, StaticRouting, IP, MLL, `CSMA_ALOHA`, PHY — with
two adaptations: the application is a plain `UW/CBR` generator instead of
the socket-facing `UW/APPLICATION` of the real-time sample, and the PHY is
the simulated underwater BPSK radio instead of the external MODA modem
interface (this is an offline campaign, not a sea trial; the MODA
interface and its UW/AL packers model the real SuM modem's 64-byte frame
splitting, which in pure simulation would only add serialization
overhead, so they are omitted and the acoustic arm is modeled by its
rate, power and geometry as before).

The MAC runs in **NO-ACK mode**, the sample's own choice
(`$mac_ setNoAckMode`). The two-modem link has a single transmitter
(the sink's application is never started, and without ACKs the sink never
answers), so acknowledgements and backoff would halve the throughput for
zero reliability gain. The listen window is a nominal one-microsecond
sense period. The arm's service ceiling is therefore the PHY
serialization rate itself:

```text
R_acoustic,max = R_phy / (1 + hdr_onair/payload) ~= 2.2 kbit/s at 125 B
```

instead of the TDMA generation's one-packet-per-frame bound
(~640 bit/s at this geometry). Every packet costs one airtime
(0.413 s at 125 B over 500 m) plus the 0.33 s propagation: the measured
mean delay at 500 m drops from ~2.4 s (TDMA frame wait) to ~0.75 s
(serialization + propagation only).

### 3.2 Optical chain: CSMA/ALOHA with optical-scale timings

The optical chain keeps the dual-head relay boxes and runs the full
CSMA/ALOHA acknowledgement machinery on every head. A transmitting head

1. senses the channel for a random listen window,
2. transmits the DATA when its PHY reports no reception in progress,
3. waits for the receiving head's MAC ACK, and
4. on a missing ACK retries with an exponentially growing backoff until
   `max_tx_tries` (5), after which the packet is dropped and counted.

Every protocol timing is DERIVED from two physical quantities — the packet
airtime and the one-hop propagation delay — never from the stock DESERT
defaults, which are acoustic-scale (listen 0.5 s, ACK timeout 5 s, wait
constant 0.1 s, backoff tuner 1). On the 10 Mbit/s optical PHY those
defaults invent milliseconds to seconds of MAC delay per packet; the
preset `optical-aloha-stock-timing` demonstrates the pathology on the
headline link (measured mean delay 4.75 s, p95 5.6 s, against 2.9 ms and
3.2 ms for the derived timings).

**On-air accounting.** The CBR module sets the packet size directly; only
the UDP (2 B: ports) and IP (2 B: addresses) headers are added on the way
down, so the true serialized packet is `pktsize + 4` (measured on the
acoustic link: a 125 B payload serializes as 0.4128 s at 2.5 kbit/s =
129 B on air). The earlier generations counted `pktsize + 16 B`; the
difference was absorbed by the TDMA slot guard, but the CSMA timings must
match the real serialization exactly:

```text
airtime       = 8 (Lp + 2 + 2) / R_phy
ack_airtime   = 8 * 10 B / R_phy
prop          = d / (2.25e8 m/s)          (optical speed in water)
```

**The two round trips.** The MAC's adaptive ACK timeout is a smoothed RTT
sampled from the START of the DATA transmission, so it converges to the
full round trip; the sender's actual wait, however, only has to cover the
ACK flight after its own airtime has elapsed. Both quantities are needed:

```text
rtt_flight = 2 prop + ack_airtime
rtt_mac    = airtime + 2 prop + ack_airtime
```

**Derived timings.**

```text
wait_costant = rtt_flight
listen_time  = 2 airtime + 4 prop
ack_timeout  = rtt_mac                (initial; the MAC then adapts)
backoff_tuner = airtime / rtt_mac
```

- `wait_costant` is the safety margin the MAC adds to every listen window
  and (twice) to every ACK wait. It is the load-bearing correction of
  this study: without it the smoothed RTT — which starts from zero —
  would make every ACK wait too short, every acknowledgement would time
  out, no RTT sample would ever be taken from inside an active wait, and
  the timeout would never converge. With the margin the first ACKs are
  captured and the adaptive timeout locks onto the real round trip.
- `listen_time` gives a uniform sense window with mean one DATA airtime:
  long enough to catch a neighbour's DATA + ACK exchange, short enough
  to keep the pipeline idle gaps at packet-time scale.
- `backoff_tuner` normalizes the MAC's backoff draw

  ```text
  backoff(stage c) = tuner * U(0,1) * 2 * rtt_adaptive * 2^c
  ```

  so the mean stage-0 backoff equals one DATA airtime (the classic
  "one packet time" contention window), doubling per retry stage and
  capped at `2^4`. For 125 B at 10 Mbit/s over 38.5 m hops the derived
  numbers are: airtime 103.2 µs, listen 207 µs, initial ACK timeout
  112 µs, mean stage-0 backoff 103 µs, stage-4 ceiling 1.65 ms.

**Why the backoff matters.** In the TDMA generation the pipeline capacity
was the frame: 15 transmitting slots of 1.113 ms (airtime + propagation +
guard) made 15.6 ms per frame, one packet per slot per frame, and a
~64 kbit/s ceiling at 13 hops — two orders of magnitude below the PHY. The
CSMA/ALOHA cycle replaces the frame:

```text
cycle = listen(mean) + airtime + ack_flight ~= 220 us per hop
ideal serialization ceiling ~= 1/cycle ~= 4.4 Mbit/s offered at 125 B
```

and the measured chain saturates near 0.7--0.9 Mbit/s delivered
(the ALOHA efficiency of a single collision domain, Section 3.3), with
`PDR >= 0.95` up to the mid-hundreds of kbit/s. The full campaign
numbers, including the exact service knee, are in `README.md`.

**Collisions, retries, duplicates.** A relay's two heads can now be active
in the same instant (the DOWN head may transmit while its own UP head
receives or acknowledges); the plain optical model sees that interference
at distance zero and corrupts the overlapped reception — the v4 method
avoided this by TDMA time-separation, v5 accepts it and recovers by
retransmission. Far-field overlaps below the sync threshold cannot be
sensed at all and corrupt silently. When a DATA arrives but its ACK is
lost, the sender retransmits: the duplicate crosses the chain and is
dropped by the sink CBR's sequence-number filter, so duplicates cost
airtime and energy but never inflate the delivered-packet count.

### 3.3 The single-collision-domain ceiling

Because any concurrent energy anywhere corrupts any ongoing reception
(Section 2.1), the whole chain behaves as one shared ALOHA channel: the
delivered rate at saturation is the ALOHA-efficiency fraction of the
serialization duty. The measured knee of the 13-hop chain: offered loads
up to ~500 kbit/s pass with `PDR >= 0.99`; ~800 kbit/s gives PDR ~0.85;
saturation delivers ~0.72 Mbit/s (18% of the ~4 Mbit/s ideal duty — the
classic ALOHA maximum). This is a model-limited result, not a MAC-tuning
failure: a SINR-graded optical PHY (instead of the binary
any-energy-is-fatal rule) would allow spatial reuse far beyond this
study's ceiling. The numbers above are therefore a conservative floor for
CSMA/ALOHA on this channel model, and still one order of magnitude above
the TDMA pipeline bound it replaces.

## 4. Metrics

Let `S` be the number of CBR packets generated at the source, `R` the
number of successfully received at the sink (unique sequence numbers:
the sink CBR drops MAC-retry duplicates), `Lp` the application payload in
bits, `T_traffic` the source traffic interval, `T_power` the interval for
which modems remain powered, and `M` the number of deployed modems.

```text
PDR          = R / S
G_E2E        = R Lp / T_traffic
T_E2E,mean   = (1/R) sum_i (t_rx,i - t_tx,i)
T_E2E,p95    = 95th percentile of the same per-packet delays
E_tot        = sum_m [ P_tx,electrical,m (t_data,m + t_ack,m)
                        + P_rx/idle,m (T_power - t_data,m - t_ack,m) ]
E_b          = E_tot / (R Lp)
```

`t_data,m` is the number of DATA transmissions (retransmissions included)
by modem `m` times the DATA airtime; `t_ack,m` is the number of ACK
transmissions times the ACK airtime. Retry airtime is therefore billed to
the arm that causes it. Goodput uses the CBR traffic interval, while
energy uses `T_power = sim_end_s` (modems are powered from `t = 0` until
the run halts; the CSMA MAC has no start/stop commands). The per-edge
delivery ratio reported by the runner is `accepted / forwarded` — packets
the next head accepted over packets the IP layer handed to this edge's
transmitting head — which is duplicate-free under retransmissions.

Electrical power assumptions are unchanged:

| | `P_tx` | `P_rx` |
|---|---:|---:|
| acoustic | 20 W | 0.4 W |
| optical | 17 W (upper end of published 2--17 W TX consumption) | 2 W |

The 17 W electrical draw is not fed into the optical link budget. The
DESERT PHY instead uses an effective `P_tx,eff = 0.8` parameter calibrated
to the 50 m pure-sea reach in this threshold model.

## 5. Fixed-500 m headline campaign

The report campaign keeps the TDMA generation's design and extends the
offered-load grid upward, because the whole point of the MAC change is to
bracket the new service knee:

- `D = 500 m`, pure sea, `N = 13`, `d = 38.46 m`, `26` optical modems;
- offered loads `200 bit/s ... 5 Mbit/s` (18 log-spaced points, the old
  grid plus 100 kbit/s ... 5 Mbit/s), 125 B Poisson traffic, 10 seeds;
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

## 6. Sweeps

1. **Distance x turbidity.** `D = 25, 50, 100, 200, 500, 1000 m`; four water
   profiles; 125 B; 200 bit/s offered. Chains beyond the scenario's
   254-hop address space (turbid harbor at 1 km) are reported in the
   feasibility table rather than simulated.
2. **Offered load at 500 m, pure sea.** 100 bit/s ... 5 Mbit/s, 125 B,
   2 seeds per point. The extended upper decade brackets the CSMA
   saturation knee.
3. **Hop count x sway.** `D = 1 km`, `N = 20, 25, 30, 40, 50`; DESERT anchor
   at `sigma = 0`; geometric Monte Carlo for `sigma = 0 ... 20 deg`.
4. **Packet size x distance.** `Lp = 64, 125, 256, 512, 1024 B`;
   `D = 100, 500, 1000 m`; fixed 10 s CBR period so the comparison is at low
   load and serialization dominates.

All CBR arrivals are Poisson. Each case is run with a separate RNG
substream; the CSMA listen and backoff draws share it, so different
seeds produce independent contention patterns as well as independent
arrivals. Seed-level means and 95% confidence intervals are reported for
continuous metrics. PDR is reported as aggregate received/sent packets
with a Wilson interval. The delay tail is the mean of each run's p95 with
a 95% confidence interval across seeds; a pooled packet p95 is retained as
a descriptive secondary statistic.

## 7. What is not modelled

- Real LUMA X-UV modulation/FEC/auto-gain and the real SubseaPulse SUM
  framing. The acoustic arm follows the `test_uwmodamodem.tcl` stack
  LAYOUT but omits the real-time MODA interface and its UW/AL packers
  (64-byte frame splitting): in pure simulation they only add
  serialization overhead. Both arms remain modeled by rate, power and
  geometry.
- Time-varying or depth-dependent ambient-light profiles, turbulence,
  fading, and independent misalignment in DESERT itself. A fixed ambient
  photocurrent is configured.
- SINR-graded optical reception. The stock threshold PHY marks ANY
  concurrent received power as fatal to an ongoing reception; the chain
  is therefore one collision domain and the measured saturation is the
  ALOHA-efficiency ceiling of that model (Section 3.3).
- Sleep/wake-up duty cycling. Every modem is on for the whole mission.
- Battery capacity, DC/DC conversion, and thermal effects.
- Full-duplex optical relaying. The two heads of a relay may now overlap
  in time, but each overlapping event costs a corrupted reception and a
  retry; no spatial-reuse or full-duplex gain is claimed.
- RTS/CTS or any busy-tone reservation. The hidden far field (below
  threshold, still interfering) is unreachable by carrier sensing.
- Any routing or MAC discovery overhead; static routes are installed
  before the run.

## 8. Reproducing

```console
cd <optical sample directory>
python3 simulation/run.py calibrate-effective
python3 simulation/run.py headline        # fixed-500 m report campaign
python3 simulation/run.py report-figures  # copy report data and draw figures
python3 simulation/check.py

# Optional: regenerate the exploratory grids.
python3 simulation/run.py all

# Optional: one simulation from simulation/presets.yaml (needs PyYAML).
python3 simulation/run.py quick optical-500m
python3 simulation/run.py quick optical-aloha-stock-timing  # wrong-timing demo

# Optional: one raw scenario run; every TCL parameter is listed in the script.
./simulation/run_sim.sh
```

Use the Python environment that provides `numpy`, `pandas` and
`matplotlib` (for example `/tmp/opencode/venv/bin/python`); `run.py quick`
also needs `pyyaml`.

`run.py` uses `DESERT_buildCopy_LOCAL/bin/ns` located by walking up from
the sample directory. Raw per-run logs are under `data/<sweep>/runs/<case>/`;
derived CSVs are one level up. The report-facing assets are exported to
`reportV5/` next to the outer report project; the `reportV4` project of
the TDMA generation is never touched.
