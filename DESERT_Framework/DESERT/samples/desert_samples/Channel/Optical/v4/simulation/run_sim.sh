#!/usr/bin/env bash
# Manual single runs of the optical chain scenario.
#
# Every parameter of scenarios/optical_line.tcl is listed below with the
# comment that describes it.  Change a value, run the script and read the
# printed metrics:
#
#     ./run_sim.sh                  # run with the values listed below
#     ./run_sim.sh water_c=0.32     # plus one-off key=value overrides
#                                   # (same names as below, last one wins)
#
# The script finds DESERT_buildCopy_LOCAL/bin/ns on its own, so the DESERT
# environment does not need to be sourced.  Each run happens in its own
# scratch folder, data/manual/runs/<RUN_LABEL>/, and keeps the full ns
# output as ns.out; that folder is ignored by Git.  Running the same label
# again replaces it; change RUN_LABEL to keep configurations side by side.

set -euo pipefail

# Scratch folder name under data/manual/runs/ (re-created on every run).
RUN_LABEL="test"

# ------------------------- traffic and schedule --------------------------
STARTTIME="0.1"         # s: sender application start time
STOPTIME="30"           # s: sender application stop time
CBR_PERIOD="1.0"        # s: mean inter-packet time (Poisson)
PKTSIZE="125"           # byte: application payload
POISSON_TRAFFIC="1"     # 0=periodic CBR, 1=Poisson CBR
RNGSTREAM="1"           # RNG substream (one per repetition)

# ------------------------------- topology ---------------------------------
# n_relays counts relay BOXES, not modem nodes: water hops = n_relays + 1,
# optical modems = 2 * n_relays + 2.
N_RELAYS="4"            # relay boxes with two heads each
HOP_LENGTH="50.0"       # m: distance between physical nodes
DEPTH="-10"             # m: shared depth of every modem

# ------------------------------ water channel -----------------------------
# c(395 nm) = a + b in 1/m.  Representative profiles:
# 0.05 pure sea, 0.10 clear ocean, 0.32 coastal, 1.64 turbid harbor.
WATER_C="0.05"          # 1/m: extinction coefficient

# ------------------ optical physical layer (LUMA X-UV) -------------------
FREQ="7.59e14"            # Hz: 395 nm near-UV carrier
BW="10000000"             # Hz: signal bandwidth
BITRATE="10000000"        # bit/s
PHY_LAUNCH_POWER="0.8"    # effective PHY parameter, not electrical draw
ACQ_THRESHOLD_DB="15.0"   # dB: acquisition threshold
THETA="0.524"             # rad: 30 degree beam half-angle
ID="1.0e-9"               # A: photodiode dark current
IL="1.0e-6"               # A: ambient background photocurrent
SHUNT_RESISTANCE="1.49e9" # ohm: receiver shunt resistance
SENSITIVITY="0.26"        # A/W: photodiode sensitivity
TEMPERATURE="313.15"      # K: receiver temperature
RX_AREA="330.06e-6"       # m^2: receiver aperture area
TX_AREA="36e-6"           # m^2: transmitter aperture area

# --------------------------------- TDMA -----------------------------------
# The frame is a repeating grid of transmission slots; every modem owns one
# slot (layout described in the scenario file) and may transmit only inside
# it.  One packet per slot per frame is what caps the chain's pipeline
# capacity.
FRAME_DURATION="0.1"      # s: placeholder; the real frame is derived from
                          #     airtime, propagation and guard_time below
AUTO_FRAME_DURATION="1"   # documentation only; the frame is set explicitly
GUARD_TIME="0.001"        # s: per-slot guard for late energy and processing
MAX_PACKET_PER_SLOT="1"   # pipeline capacity: packets per modem per frame
QUEUE_SIZE="4096"         # packets a modem buffers while waiting for its
                          #     slot
DROP_OLD="0"              # 0: drop the NEW packet when full (the overload
                          #    loss mode)

# ---------------------------------------------------------------------------
# One key=value per parameter, using the scenario's own opt() names.  Any
# arguments passed to this script itself are appended and win over the
# values listed above.
PARAMS=(
    "starttime=$STARTTIME"
    "stoptime=$STOPTIME"
    "cbr_period=$CBR_PERIOD"
    "pktsize=$PKTSIZE"
    "poisson_traffic=$POISSON_TRAFFIC"
    "rngstream=$RNGSTREAM"
    "n_relays=$N_RELAYS"
    "hop_length=$HOP_LENGTH"
    "depth=$DEPTH"
    "water_c=$WATER_C"
    "freq=$FREQ"
    "bw=$BW"
    "bitrate=$BITRATE"
    "phy_launch_power=$PHY_LAUNCH_POWER"
    "acq_threshold_db=$ACQ_THRESHOLD_DB"
    "theta=$THETA"
    "id=$ID"
    "il=$IL"
    "shunt_resistance=$SHUNT_RESISTANCE"
    "sensitivity=$SENSITIVITY"
    "temperature=$TEMPERATURE"
    "rx_area=$RX_AREA"
    "tx_area=$TX_AREA"
    "frame_duration=$FRAME_DURATION"
    "auto_frame_duration=$AUTO_FRAME_DURATION"
    "guard_time=$GUARD_TIME"
    "max_packet_per_slot=$MAX_PACKET_PER_SLOT"
    "queue_size=$QUEUE_SIZE"
    "drop_old_=$DROP_OLD"
    "$@"
)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCENARIO="$SCRIPT_DIR/scenarios/optical_line.tcl"

# Locate the DESERT build the same way the Python runner does: walk upwards.
BUILD=""
dir="$SCRIPT_DIR"
while [ "$dir" != "/" ]; do
    if [ -x "$dir/DESERT_buildCopy_LOCAL/bin/ns" ]; then
        BUILD="$dir/DESERT_buildCopy_LOCAL"
        break
    fi
    dir="$(dirname "$dir")"
done
if [ -z "$BUILD" ]; then
    echo "error: DESERT_buildCopy_LOCAL/bin/ns not found above $SCRIPT_DIR" >&2
    exit 1
fi
export PATH="$BUILD/bin:$PATH"
export LD_LIBRARY_PATH="$BUILD/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
NS="$BUILD/bin/ns"

RUN_DIR="$SCRIPT_DIR/../data/manual/runs/$RUN_LABEL"
rm -rf "$RUN_DIR"
mkdir -p "$RUN_DIR"

echo "scenario: scenarios/optical_line.tcl"
echo "run dir : $RUN_DIR  (full ns output kept as ns.out)"
echo "command : ns optical_line.tcl ${PARAMS[*]}"
printf 'ns %s %s\n' "$SCENARIO" "${PARAMS[*]}" > "$RUN_DIR/command.txt"

cd "$RUN_DIR"
"$NS" "$SCENARIO" "${PARAMS[@]}" 2>&1 | tee ns.out

echo
echo "=== key output ==="
grep -E "^(EFFECTIVE|TDMA timing)" ns.out || true
sed -n '/^=== METRICS ===$/,/^=== END ===$/p' ns.out
sent=$(sed -n 's/^sent_packets:[[:space:]]*//p' ns.out | tail -n 1)
recv=$(sed -n 's/^received_packets:[[:space:]]*//p' ns.out | tail -n 1)
if [ -n "$sent" ] && [ "$sent" -gt 0 ] 2>/dev/null; then
    awk -v s="$sent" -v r="${recv:-0}" \
        'BEGIN { printf "PDR: %.4f (%d of %d packets)\n", r / s, r, s }'
fi
