#!/usr/bin/env bash
# Manual single runs of the readable acoustic/optical line scenarios.
#
# Every parameter of both scenarios is listed below with the comment that
# describes it.  Pick the scenario, change the values and run:
#
#     ./run_simulation.sh                        # optical, values below
#     ./run_simulation.sh acoustic               # acoustic instead
#     ./run_simulation.sh optical water_c=0.32   # one-off overrides
#     ./run_simulation.sh acoustic distance=500
#
# Optional arguments: [acoustic|optical] [key=value ...].  key=value pairs
# are appended after the listed parameters, so they win (last one wins).
# The scenarios print a human-readable summary by themselves; the full
# console output is kept in results/<RUN_LABEL>/ns.log.  Running the same
# label again replaces that folder; change RUN_LABEL to keep runs apart.
#
# The script finds DESERT_buildCopy_LOCAL/bin/ns by walking up from this
# folder, so the DESERT environment does not need to be sourced.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)

# acoustic or optical; the first argument overrides this value.
TECHNOLOGY=${TECHNOLOGY:-optical}

# Scratch folder name under results/ (re-created on every run).
RUN_LABEL="test"

# ========================= ACOUSTIC SCENARIO =============================
# Single hop between two modems.  Used only when TECHNOLOGY=acoustic.

# Traffic and schedule.
A_STARTTIME="0.1"          # s: sender application start time
A_STOPTIME="30"            # s: sender application stop time
A_CBR_PERIOD="1.0"         # s: mean inter-packet time (Poisson)
A_PKTSIZE="125"            # byte: application payload
A_POISSON_TRAFFIC="1"      # 0=periodic CBR, 1=Poisson CBR
A_RNGSTREAM="1"            # RNG substream (one per repetition)

# Topology.
A_DISTANCE="250"           # m: direct range (5 x 50 m optical hops, 4 relays)
A_DEPTH="-10"              # m: common modem depth

# Acoustic physical layer (SubseaPulse SUM-class).
A_FREQ="26000"             # Hz: acoustic center frequency
A_BW="16000"               # Hz: signal bandwidth
A_PROPAGATION_SPEED="1500" # m/s: sound speed in water
A_BITRATE="2500"           # bit/s: acoustic modem bit rate
A_TXPOWER="180"            # dB re 1 uPa at 1 m: source level
A_ACQUISITION_DB="0"       # dB: PHY acquisition threshold
A_MAX_TX_RANGE="200"       # m: PHY range parameter
A_SPREADING="1.5"          # practical spreading coefficient
A_WINDSPEED="10"           # m/s: environmental propagation input
A_SHIPPING="1"             # shipping activity used by propagation

# CSMA/ALOHA (NO-ACK, layout of test_uwmodamodem.tcl).  One transmitter,
# so the listen window is a nominal sense period and nothing else is
# configurable; the service ceiling is the PHY serialization rate.
A_LISTEN_TIME="1.0e-6"     # s: nominal carrier-sense window
A_BUFFER_PKTS="4096"       # packets buffered by the sender MAC

# ========================== OPTICAL SCENARIO =============================
# N-hop dual-head chain.  Used only when TECHNOLOGY=optical.

# Traffic and schedule.
O_STARTTIME="0.1"          # s: sender application start time
O_STOPTIME="30"            # s: sender application stop time
O_CBR_PERIOD="1.0"         # s: mean inter-packet time (Poisson)
O_PKTSIZE="125"            # byte: application payload
O_POISSON_TRAFFIC="1"      # 0=periodic CBR, 1=Poisson CBR
O_RNGSTREAM="1"            # RNG substream (one per repetition)

# Topology.  n_relays counts relay BOXES, not modem nodes:
# water hops = n_relays + 1, optical modems = 2 * n_relays + 2.
O_N_RELAYS="1"             # relay boxes with two heads each
O_HOP_LENGTH="50.0"        # m: distance between physical nodes
O_DEPTH="-10"              # m: shared depth of every modem

# Water channel.  c(395 nm) = a + b in 1/m.  Representative profiles:
# 0.05 pure sea, 0.10 clear ocean, 0.32 coastal, 1.64 turbid harbor.
O_WATER_C="0.05"           # 1/m: extinction coefficient

# Optical physical layer (LUMA X-UV class).
O_FREQ="7.59e14"           # Hz: 395 nm near-UV carrier
O_BW="10000000"            # Hz: signal bandwidth
O_BITRATE="10000000"       # bit/s
O_PHY_LAUNCH_POWER="0.8"   # effective PHY parameter, not electrical draw
O_ACQ_THRESHOLD_DB="15.0"  # dB: acquisition threshold
O_THETA="0.524"            # rad: 30 degree beam half-angle
O_ID="1.0e-9"              # A: photodiode dark current
O_IL="1.0e-6"              # A: ambient background photocurrent
O_SHUNT_RESISTANCE="1.49e9" # ohm: receiver shunt resistance
O_SENSITIVITY="0.26"       # A/W: photodiode sensitivity
O_TEMPERATURE="313.15"     # K: receiver temperature
O_RX_AREA="330.06e-6"      # m^2: receiver aperture area
O_TX_AREA="36e-6"          # m^2: transmitter aperture area

# CSMA/ALOHA parameters.  Timings marked "derived" are computed by the
# scenario from the packet airtime and the hop propagation delay when
# left EMPTY; set a value to pin one explicitly.
O_ACK_MODE="1"             # 1=CSMA ACK+backoff, 0=pure ALOHA
O_ACK_SIZE="10"            # byte: MAC acknowledgement
O_HDR_SIZE="0"             # byte: MAC header accounted on air
O_MAX_TX_TRIES="5"         # attempts per packet before MAC drop
O_ALPHA="0.8"              # RTT smoothing of the adaptive timeout
O_MAX_BACKOFF_COUNTER="4"  # caps the backoff growth at 2^4
O_BUFFER_PKTS="4096"       # packets a modem buffers while waiting
O_LISTEN_TIME=""           # s: max carrier-sense window      (derived)
O_ACK_TIMEOUT=""           # s: initial ACK wait              (derived)
O_WAIT_COSTANT=""          # s: fixed listen/ACK margin       (derived)
O_BACKOFF_TUNER=""         # backoff scale factor            (derived)

# -------------------------------------------------------------------------
# Scenario selection.  The first argument may name the scenario; any other
# argument must be a key=value override.
case "${1:-}" in
    acoustic|optical)
        TECHNOLOGY=$1
        shift
        ;;
esac
if [ "$#" -gt 0 ] && [ "${1#*=}" = "$1" ]; then
    echo "error: expected 'acoustic', 'optical' or key=value, got '$1'" >&2
    exit 1
fi

# One key=value per parameter, using the scenario's own opt() names.  The
# arguments passed to this script are appended and win over the values.
case "$TECHNOLOGY" in
    acoustic)
        SCENARIO="$HERE/acoustic_line.tcl"
        PARAMS=(
            "starttime=$A_STARTTIME"
            "stoptime=$A_STOPTIME"
            "cbr_period=$A_CBR_PERIOD"
            "pktsize=$A_PKTSIZE"
            "poisson_traffic=$A_POISSON_TRAFFIC"
            "rngstream=$A_RNGSTREAM"
            "distance=$A_DISTANCE"
            "depth=$A_DEPTH"
            "freq=$A_FREQ"
            "bw=$A_BW"
            "propagation_speed=$A_PROPAGATION_SPEED"
            "bitrate=$A_BITRATE"
            "txpower=$A_TXPOWER"
            "acquisition_db=$A_ACQUISITION_DB"
            "max_tx_range=$A_MAX_TX_RANGE"
            "spreading=$A_SPREADING"
            "windspeed=$A_WINDSPEED"
            "shipping=$A_SHIPPING"
            "listen_time=$A_LISTEN_TIME"
            "buffer_pkts=$A_BUFFER_PKTS"
        )
        ;;
    optical)
        SCENARIO="$HERE/optical_line.tcl"
        PARAMS=(
            "starttime=$O_STARTTIME"
            "stoptime=$O_STOPTIME"
            "cbr_period=$O_CBR_PERIOD"
            "pktsize=$O_PKTSIZE"
            "poisson_traffic=$O_POISSON_TRAFFIC"
            "rngstream=$O_RNGSTREAM"
            "n_relays=$O_N_RELAYS"
            "hop_length=$O_HOP_LENGTH"
            "depth=$O_DEPTH"
            "water_c=$O_WATER_C"
            "freq=$O_FREQ"
            "bw=$O_BW"
            "bitrate=$O_BITRATE"
            "phy_launch_power=$O_PHY_LAUNCH_POWER"
            "acq_threshold_db=$O_ACQ_THRESHOLD_DB"
            "theta=$O_THETA"
            "id=$O_ID"
            "il=$O_IL"
            "shunt_resistance=$O_SHUNT_RESISTANCE"
            "sensitivity=$O_SENSITIVITY"
            "temperature=$O_TEMPERATURE"
            "rx_area=$O_RX_AREA"
            "tx_area=$O_TX_AREA"
            "ack_mode=$O_ACK_MODE"
            "ack_size=$O_ACK_SIZE"
            "hdr_size=$O_HDR_SIZE"
            "max_tx_tries=$O_MAX_TX_TRIES"
            "alpha=$O_ALPHA"
            "max_backoff_counter=$O_MAX_BACKOFF_COUNTER"
            "buffer_pkts=$O_BUFFER_PKTS"
        )
        for KEY_VAR in O_LISTEN_TIME O_ACK_TIMEOUT O_WAIT_COSTANT O_BACKOFF_TUNER; do
            VALUE="${!KEY_VAR}"
            if [ -n "$VALUE" ]; then
                KEY="$(echo "$KEY_VAR" | sed 's/^O_//' | tr 'A-Z_' 'a-z_')"
                PARAMS+=("$KEY=$VALUE")
            fi
        done
        ;;
    *)
        echo "error: TECHNOLOGY must be 'acoustic' or 'optical', got '$TECHNOLOGY'" >&2
        exit 1
        ;;
esac
PARAMS+=("$@")

# Locate the DESERT build the same way the Python runner does: walk upwards.
BUILD=""
dir="$HERE"
while [ "$dir" != "/" ]; do
    if [ -x "$dir/DESERT_buildCopy_LOCAL/bin/ns" ]; then
        BUILD="$dir/DESERT_buildCopy_LOCAL"
        break
    fi
    dir=$(dirname "$dir")
done
if [ -z "$BUILD" ]; then
    echo "error: DESERT_buildCopy_LOCAL/bin/ns not found above $HERE" >&2
    exit 1
fi
export PATH="$BUILD/bin:$PATH"
export LD_LIBRARY_PATH="$BUILD/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
NS="$BUILD/bin/ns"

RUN_DIR="$HERE/results/$RUN_LABEL"
rm -rf "$RUN_DIR"
mkdir -p "$RUN_DIR"

echo "scenario: $TECHNOLOGY ($(basename "$SCENARIO"))"
echo "run dir : $RUN_DIR  (full ns output kept as ns.log)"
echo "command : ns $(basename "$SCENARIO") ${PARAMS[*]}"
printf 'ns %s %s\n' "$SCENARIO" "${PARAMS[*]}" > "$RUN_DIR/command.txt"

cd "$RUN_DIR"
"$NS" "$SCENARIO" "${PARAMS[@]}" 2>&1 \
    | grep -v -e '^warning: no class variable' \
              -e '^[[:space:]]*see tcl-object.tcl' \
    | cat -s \
    | sed '/./,$!d' \
    | tee ns.log
