# Result images

| File | What it shows |
|---|---|
| `01_distance_turbidity.png` | PDR, goodput, mean delay and energy per bit vs distance for four water profiles. The one optical cell beyond the scenario's 254-hop address space (turbid harbor at 1 km) is marked as not simulated. |
| `02_hardware_scaling.png` | `2N` optical modems vs the 2 acoustic modems, and the relay density at 1 km. |
| `06_single_link_loss_pdr.png` | Single-hop optical loss with measured pass/fail markers, and the PDR threshold map for pure sea, clear ocean, coastal and turbid harbor. Stars mark `d_work`; circles mark `d_max`. |
| `03_load_energy.png` | Offered load vs delivered rate, PDR, p95 delay and energy per delivered bit. The optical idle floor is the `4N W` line. |
| `04_sway_outage.png` | Cumulative outage from Gaussian pointing sway, `1 - (1 - P_out,hop)^N`. DESERT cannot inject this natively; the curve is the geometric model described in `docs/METHOD.md`. |
| `05_packet_size_latency.png` | Acoustic serialization vs optical per-hop store-and-forward latency for packet sizes from 64 B to 1024 B. |

The corresponding data are in `../data/`. Rebuild the images with:

```console
python3 ../simulation/run.py figures
```
