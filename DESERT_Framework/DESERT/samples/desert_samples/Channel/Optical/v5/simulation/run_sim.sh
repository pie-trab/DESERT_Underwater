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

# ------------------------------ CSMA/ALOHA --------------------------------
# The MAC timings marked "derived" are computed by the scenario from the
# packet airtime and the one-hop propagation delay when left EMPTY; set a
# value to pin one explicitly.  The "stock" column is DESERT's acoustic-
# scale default for that knob, kept only for comparison runs: with the
# stock values the 10 Mbit/s optical PHY is buried under milliseconds of
# invented MAC delay (see the optical-aloha-stock-timing preset).
ACK_MODE="1"             # 1=CSMA ACK+backoff, 0=pure ALOHA   [1]
ACK_SIZE="10"            # byte: MAC acknowledgement            [10]
HDR_SIZE="0"             # byte: MAC header accounted on air    [0]
MAX_TX_TRIES="5"         # attempts per packet before MAC drop  [5]
ALPHA="0.8"              # RTT smoothing of the adaptive timeout [0.8]
MAX_BACKOFF_COUNTER="4"  # caps the backoff growth at 2^4       [4]
BUFFER_PKTS="4096"       # packets a modem buffers while waiting [4096]
LISTEN_TIME=""           # s: max carrier-sense window      derived [0.5]
ACK_TIMEOUT=""           # s: initial ACK wait              derived [5.0]
WAIT_COSTANT=""          # s: fixed listen/ACK margin       derived [0.1]
BACKOFF_TUNER=""         # backoff scale factor            derived [1]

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
    "ack_mode=$ACK_MODE"
    "ack_size=$ACK_SIZE"
    "hdr_size=$HDR_SIZE"
    "max_tx_tries=$MAX_TX_TRIES"
    "alpha=$ALPHA"
    "max_backoff_counter=$MAX_BACKOFF_COUNTER"
    "buffer_pkts=$BUFFER_PKTS"
)
# Empty values above mean "let the scenario derive it"; only the four
# derived CSMA timings are conditional, so an empty LISTEN_TIME &c. never
# reaches the scenario as an explicit override.
for KEY_VAR in LISTEN_TIME ACK_TIMEOUT WAIT_COSTANT BACKOFF_TUNER; do
    VALUE="${!KEY_VAR}"
    if [ -n "$VALUE" ]; then
        KEY="$(echo "$KEY_VAR" | tr 'A-Z_' 'a-z_')"
        PARAMS+=("$KEY=$VALUE")
    fi
done
PARAMS+=("$@")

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
grep -E "^(EFFECTIVE|CSMA timing)" ns.out || true
sed -n '/^=== METRICS ===$/,/^=== END ===$/p' ns.out
sent=$(sed -n 's/^sent_packets:[[:space:]]*//p' ns.out | tail -n 1)
recv=$(sed -n 's/^received_packets:[[:space:]]*//p' ns.out | tail -n 1)
if [ -n "$sent" ] && [ "$sent" -gt 0 ] 2>/dev/null; then
    awk -v s="$sent" -v r="${recv:-0}" \
        'BEGIN { printf "PDR: %.4f (%d of %d packets)\n", r / s, r, s }'
fi
