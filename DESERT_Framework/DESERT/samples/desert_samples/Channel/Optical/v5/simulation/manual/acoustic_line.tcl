#
# Single-hop acoustic reference for the CSMA/ALOHA study.
#
#   modem 0 (CBR source) ---- D metres ---- modem 1 (sink)
#
# Stack, following the layout of DESERT's test_uwmodamodem.tcl sample
# (PHY/test_uwmodamodem.tcl): application -> UDP -> StaticRouting -> IP
# -> MLL -> CSMA_ALOHA -> PHY.  Two adaptations, both requested by this
# study:
#   - the application is a plain UW/CBR generator instead of the
#     socket-facing UW/APPLICATION of the real-time sample;
#   - the PHY is the SIMULATED underwater acoustic BPSK radio
#     (Module/UW/PHYSICAL + UnderwaterChannel), not the external MODA
#     modem interface, because this is an offline campaign, not a
#     sea trial.  The MODA interface and its UW/AL packers model the
#     real modem's 64-byte frame splitting; in pure simulation they
#     would only add serialization overhead, so they are omitted and
#     the acoustic arm is modeled by its rate, power and geometry, as
#     in the earlier generations of this study.
#
# MAC: Module/UW/CSMA_ALOHA in NO-ACK mode, exactly as in the DESERT
# sample (its `$mac_ setNoAckMode`).  The two-modem link has no
# contention (only the source ever transmits), so acknowledgements and
# their backoff would halve the throughput for no reliability gain.
# The MAC's job here is to transmit a packet the moment one is queued,
# after a nominal listen window: the link's service ceiling becomes the
# PHY serialization rate itself instead of the old TDMA frame grid.
# The best possible performance of this PHY is therefore measured, and
# the scenario stays as simple as the DESERT sample it follows.
#
# The hardware values follow a SubseaPulse SUM-class link: 26 kHz
# carrier, 16 kHz bandwidth, 2.5 kbit/s, 180 dB source level, 20 W
# electrical TX, 0.4 W receive/idle.
#
# RUNNING
# -------
#   ns acoustic_line.tcl \
#       n_relays cbr_period packet_size distance depth stop_time \
#       rngstream poisson_traffic
#
# n_relays is accepted but ignored (the acoustic path is always one hop).
#

################################
# User-changeable parameters    #
################################

# Topology and traffic.
set opt(nn)                 2         ;# number of acoustic modems
set opt(sender_id)          0         ;# CBR transmitter
set opt(receiver_id)        1         ;# CBR receiver
set opt(starttime)          0.1       ;# s: CBR start time
set opt(stoptime)           30.0      ;# s: CBR stop time
set opt(cbr_period)         1.0       ;# s: mean inter-packet time (Poisson)
set opt(pktsize)            125       ;# byte: application payload
set opt(poisson_traffic)    1         ;# 0=periodic CBR, 1=Poisson CBR
set opt(rngstream)          1         ;# RNG substream (one per repetition)
set opt(distance)           1000.0    ;# m: direct transmitter/receiver range
set opt(depth)              -10.0     ;# m: common modem depth

# Acoustic physical-layer parameters (SubseaPulse SUM-class).
set opt(freq)               26000.0   ;# Hz: acoustic center frequency
set opt(bw)                 16000.0   ;# Hz: signal bandwidth
set opt(propagation_speed)  1500.0    ;# m/s: sound speed in water
set opt(bitrate)            2500.0    ;# bit/s: acoustic modem bit rate
set opt(txpower)            180.0     ;# dB re 1 uPa at 1 m: source level
# 0 dB acquisition: the PHY syncs on every packet and the built-in BPSK
# BER/SNR curve (%PER = 1-(1-.5*erfc(sqrt(SINR)))^nbits) then produces
# graded losses as the distance grows.  With the historical 15 dB gate
# every acquired packet had BER ~ 1e-15, the curve was unreachable, and
# the link degenerated into a binary ~1147 m cliff (measured: 100 %
# delivery at 1146 m, zero at 1147 m).
set opt(acquisition_db)     0.0       ;# dB: PHY acquisition threshold
set opt(max_tx_range)       200.0     ;# m: PHY range parameter (not a hard cutoff with optimization off)
set opt(spreading)          1.5       ;# practical spreading coefficient
set opt(windspeed)          10.0      ;# m/s: environmental propagation input
set opt(shipping)           1         ;# shipping activity used by propagation

# CSMA/ALOHA parameters (NO-ACK mode, layout of test_uwmodamodem.tcl).
# The link has one transmitter, so the listen window is a nominal sense
# period, not a contention spreader: it is kept at one microsecond so
# the service rate is the PHY serialization rate.  The ACK parameters
# are printed for completeness but never used in NO_ACK mode (the MAC
# schedules no ACK timer and no backoff timer without acknowledgements).
set opt(ack_mode)           0         ;# fixed: NO-ACK pure ALOHA service
set opt(ack_size)           10        ;# byte: unused in NO-ACK mode
set opt(hdr_size)           0         ;# byte: MAC header accounted on air
set opt(max_tx_tries)       1         ;# unused in NO-ACK mode (no retransmissions)
set opt(alpha)              0.8      ;# unused in NO-ACK mode
set opt(max_backoff_counter) 4       ;# unused in NO-ACK mode
set opt(buffer_pkts)        4096      ;# packets buffered by the sender MAC
set opt(listen_time)        1.0e-6    ;# s: nominal carrier-sense window
set opt(ack_timeout)        ""        ;# s: unused ("" = derive for the banner)
set opt(wait_costant)       0.0       ;# s: no fixed margin on the listen window
set opt(backoff_tuner)      1.0       ;# unused in NO-ACK mode

# Diagnostics and traces.
set opt(verbose)            1         ;# 1=print the final packet summary
set opt(debug)              0
set opt(trace_files)        0         ;# 1=write trace files beside script
set opt(trace_prefix)       "acoustic_line_csma"
set opt(maxinterval)        200.0     ;# s: interference history window

################################
# Optional command-line values  #
################################

if {$argc != 8} {
    puts "Usage: ns acoustic_line.tcl n_relays cbr_period packet_size distance depth stop_time rngstream poisson_traffic"
    exit 1
}
set opt(n_relays)        [lindex $argv 0]   ;# accepted, ignored (single link)
set opt(cbr_period)      [lindex $argv 1]
set opt(pktsize)         [lindex $argv 2]
set opt(distance)        [lindex $argv 3]
set opt(depth)           [lindex $argv 4]
set opt(stoptime)        [lindex $argv 5]
set opt(rngstream)       [lindex $argv 6]
set opt(poisson_traffic) [lindex $argv 7]

################################
# DESERT library loading       #
################################

load libMiracle.so
load libMiracleBasicMovement.so
load libuwip.so
load libuwstaticrouting.so
load libmphy.so
load libmmac.so
load libuwmmac_clmsgs.so
load libuwphy_clmsgs.so
load libuwmll.so
load libuwudp.so
load libuwcbr.so
load libuwcsmaaloha.so
load libuwinterference.so
load libUwmStd.so
load libuwstats_utilities.so
load libuwphysical.so

################################
# Simulator and random streams #
################################

set ns [new Simulator]
$ns use-Miracle

global defaultRNG
for {set k 0} {$k < $opt(rngstream)} {incr k} {
    $defaultRNG next-substream
}

################################
# Trace files                  #
################################

if {$opt(trace_files)} {
    set opt(tracefile)   [open "$opt(trace_prefix).tr" w]
    set opt(cltracefile) [open "$opt(trace_prefix).cltr" w]
} else {
    set opt(tracefile)   [open "/dev/null" w]
    set opt(cltracefile) [open "/dev/null" w]
}

################################
# Module-wide configuration    #
################################

Module/UW/CBR set packetSize_         $opt(pktsize)
Module/UW/CBR set period_             $opt(cbr_period)
Module/UW/CBR set PoissonTraffic_     $opt(poisson_traffic)
Module/UW/CBR set tracefile_enabler_  1
Module/UW/CBR set debug_              $opt(debug)

# The MAC timings derive from the complete simulated protocol packet as
# it is serialized by the PHY, so the header sizes are queried from the
# loaded DESERT modules rather than hand-tuned constants.  One throwaway
# instance per header-bearing class is created for the query; the
# instances are never connected to a node and never started.
#
# On-air accounting note (measured: a 125 B payload serializes as
# 0.4128 s at 2.5 kbit/s = 129 B on air): the CBR module sets
# ch->size() = packetSize_ directly, so the conceptual CBR header is
# already included in the payload size; only the UDP (2 B) and IP (2 B)
# modules ADD their struct sizes on the way down.  The true on-air
# packet is therefore pktsize + udp_header + ip_header.
Module/UW/CSMA_ALOHA set debug_       $opt(debug)
set probe_cbr [new Module/UW/CBR]
set probe_udp [new Module/UW/UDP]
set probe_ip  [new Module/UW/IP]
set opt(cbr_header_bytes) [$probe_cbr getcbrheadersize]
set opt(udp_header_bytes) [$probe_udp getudpheadersize]
set opt(ip_header_bytes)  [$probe_ip  getipheadersize]
set opt(header_bytes) [expr {$opt(cbr_header_bytes) +
    $opt(udp_header_bytes) + $opt(ip_header_bytes)}]
set opt(header_bytes_onair) [expr {$opt(udp_header_bytes) +
    $opt(ip_header_bytes)}]
set opt(packet_bytes) [expr {$opt(pktsize) + $opt(header_bytes_onair)}]

set opt(airtime) [expr {8.0 * $opt(packet_bytes) / $opt(bitrate)}]
set opt(ack_airtime) [expr {8.0 * $opt(ack_size) / $opt(bitrate)}]
set opt(propagation_delay) [expr {$opt(distance) /
    $opt(propagation_speed)}]
set opt(rtt_estimate) [expr {2.0 * $opt(propagation_delay) +
    $opt(ack_airtime)}]
set opt(rtt_mac_estimate) [expr {$opt(airtime) +
    2.0 * $opt(propagation_delay) + $opt(ack_airtime)}]
if {$opt(ack_timeout) eq ""} {
    set opt(ack_timeout) $opt(rtt_mac_estimate)
}

# CSMA/ALOHA class defaults, read at instance construction.
Module/UW/CSMA_ALOHA set HDR_size_            $opt(hdr_size)
Module/UW/CSMA_ALOHA set ACK_size_            $opt(ack_size)
Module/UW/CSMA_ALOHA set max_tx_tries_        $opt(max_tx_tries)
Module/UW/CSMA_ALOHA set wait_costant_        $opt(wait_costant)
Module/UW/CSMA_ALOHA set max_payload_         $opt(pktsize)
Module/UW/CSMA_ALOHA set ACK_timeout_          $opt(ack_timeout)
Module/UW/CSMA_ALOHA set alpha_               $opt(alpha)
Module/UW/CSMA_ALOHA set backoff_tuner_       $opt(backoff_tuner)
Module/UW/CSMA_ALOHA set buffer_pkts_         $opt(buffer_pkts)
Module/UW/CSMA_ALOHA set max_backoff_counter_ $opt(max_backoff_counter)
Module/UW/CSMA_ALOHA set listen_time_         $opt(listen_time)

# Standard underwater acoustic propagation.
MPropagation/Underwater set practicalSpreading_ $opt(spreading)
MPropagation/Underwater set debug_              $opt(debug)
MPropagation/Underwater set windspeed_ $opt(windspeed)
MPropagation/Underwater set shipping_ $opt(shipping)

set channel [new Module/UnderwaterChannel]
set propagation [new MPropagation/Underwater]
set data_mask [new MSpectralMask/Rect]
$data_mask setFreq              $opt(freq)
$data_mask setBandwidth         $opt(bw)
$data_mask setPropagationSpeed  $opt(propagation_speed)

Module/UW/PHYSICAL set BitRate_                 $opt(bitrate)
Module/UW/PHYSICAL set AcquisitionThreshold_dB_ $opt(acquisition_db)
Module/UW/PHYSICAL set RxSnrPenalty_dB_         0
Module/UW/PHYSICAL set TxSPLMargin_dB_          0
Module/UW/PHYSICAL set MaxTxSPL_dB_             $opt(txpower)
Module/UW/PHYSICAL set MinTxSPL_dB_             10
Module/UW/PHYSICAL set MaxTxRange_              $opt(max_tx_range)
Module/UW/PHYSICAL set PER_target_              0
Module/UW/PHYSICAL set CentralFreqOptimization_ 0
Module/UW/PHYSICAL set BandwidthOptimization_   0
Module/UW/PHYSICAL set SPLOptimization_         0
Module/UW/PHYSICAL set debug_                   $opt(debug)

################################
# Node-construction procedure  #
################################

# One acoustic modem, following the module order of
# PHY/test_uwmodamodem.tcl: CBR -> UDP -> StaticRouting -> IP -> MLL ->
# CSMA_ALOHA -> UW/PHYSICAL.
proc createAcousticNode {id} {
    global ns channel opt node cbr udp ipr ipif mll mac phy position portnum
    global data_mask propagation interf_data

    set node($id) [$ns create-M_Node $opt(tracefile) $opt(cltracefile)]

    set other [expr {1 - $id}]
    set cbr($id,$other) [new Module/UW/CBR]
    $node($id) addModule 7 $cbr($id,$other) 1 "CBR"

    set udp($id)  [new Module/UW/UDP]
    set ipr($id)  [new Module/UW/StaticRouting]
    set ipif($id) [new Module/UW/IP]
    set mll($id)  [new Module/UW/MLL]
    set mac($id)  [new Module/UW/CSMA_ALOHA]
    set phy($id)  [new Module/UW/PHYSICAL]

    $node($id) addModule 6 $udp($id)  1 "UDP"
    $node($id) addModule 5 $ipr($id)  1 "IPR"
    $node($id) addModule 4 $ipif($id) 1 "IPF"
    $node($id) addModule 3 $mll($id)  1 "MLL"
    $node($id) addModule 2 $mac($id)  1 "MAC"
    $node($id) addModule 1 $phy($id)  1 "PHY"

    $node($id) setConnection $cbr($id,$other) $udp($id) 0
    set portnum($id,$other) [$udp($id) assignPort $cbr($id,$other)]
    $node($id) setConnection $udp($id)  $ipr($id)  1
    $node($id) setConnection $ipr($id)  $ipif($id) 1
    $node($id) setConnection $ipif($id) $mll($id)  1
    $node($id) setConnection $mll($id)  $mac($id)  1
    $node($id) setConnection $mac($id)  $phy($id)  1
    $node($id) addToChannel $channel $phy($id) 1

    $ipif($id) addr [expr {$id + 1}]
    $mac($id) setMacAddr [expr {$id + 1}]
    # The DESERT sample's choice: NO-ACK mode, the best and simplest
    # service a single-transmitter link can have.
    $mac($id) setNoAckMode
    $mac($id) initialize

    # Strict 1D line: source at x = 0, sink at x = distance.
    set position($id) [new Position/BM]
    $node($id) addPosition $position($id)
    if {$id == 0} {
        $position($id) setX_ 0.0
    } else {
        $position($id) setX_ $opt(distance)
    }
    $position($id) setY_ 0.0
    $position($id) setZ_ $opt(depth)

    # Each PHY gets its own interference history while sharing the same
    # acoustic propagation and spectral-mask objects.
    set interf_data($id) [new Module/UW/INTERFERENCE]
    $interf_data($id) set maxinterval_ $opt(maxinterval)
    $interf_data($id) set debug_       $opt(debug)
    $phy($id) setPropagation     $propagation
    $phy($id) setSpectralMask    $data_mask
    $phy($id) setInterference    $interf_data($id)
    $phy($id) setInterferenceModel "MEANPOWER"
}

for {set id 0} {$id < $opt(nn)} {incr id} {
    createAcousticNode $id
}

# The sink writes one line per received payload packet.  The runner uses it
# for the 95th-percentile end-to-end delay; the CBR summary itself exposes
# only mean and standard deviation.
$cbr($opt(receiver_id),$opt(sender_id)) setLogSuffix "_sink"

puts "EFFECTIVE acoustic: mac_class=[$mac(0) info class] phy_class=[$phy(0) info class] channel_class=[$channel info class] propagation_class=[$propagation info class] bitrate=$opt(bitrate) acquisition_db=$opt(acquisition_db) max_tx_range=$opt(max_tx_range) ack_mode=$opt(ack_mode) listen_time_s=$opt(listen_time)"

# sim_end stops the run only after the last packet has drained: one
# serialization plus one propagation from stoptime, plus headroom.  A
# residual MAC queue at that point is saturation behaviour (see the
# runner), never a silent truncation of the tail.
set opt(sim_end) [expr {$opt(stoptime) +
    2.0 * $opt(airtime) + $opt(propagation_delay) + 0.5}]
puts "CSMA timing: technology=acoustic mac=csma_aloha_noack modems=2 hop_count=1 header_bytes_conceptual=$opt(header_bytes) header_bytes_onair=$opt(header_bytes_onair) packet_bytes=$opt(packet_bytes) airtime_s=$opt(airtime) propagation_s=$opt(propagation_delay) listen_time_s=$opt(listen_time) buffer_pkts=$opt(buffer_pkts)"

################################
# Addresses, ports and routes  #
################################

$cbr($opt(sender_id),$opt(receiver_id)) set destAddr_ [$ipif($opt(receiver_id)) addr]
$cbr($opt(sender_id),$opt(receiver_id)) set destPort_ $portnum($opt(receiver_id),$opt(sender_id))

for {set src 0} {$src < $opt(nn)} {incr src} {
    for {set dst 0} {$dst < $opt(nn)} {incr dst} {
        if {$src != $dst} {
            $mll($src) addentry [$ipif($dst) addr] [$mac($dst) addr]
            $ipr($src) addRoute [$ipif($dst) addr] [$ipif($dst) addr]
        }
    }
}

################################
# Start/stop schedule          #
################################

# The CSMA/ALOHA MAC has no start/stop commands: both modems are active
# from t = 0 to the halt, which is the always-on deployment the study's
# energy accounting bills.  Only the source application runs.
$ns at $opt(starttime) "$cbr($opt(sender_id),$opt(receiver_id)) start"
$ns at $opt(stoptime)  "$cbr($opt(sender_id),$opt(receiver_id)) stop"

################################
# End-of summary block         #
################################

# Machine-readable block parsed by the experiment runner:
#   sent/received   = CBR counters at the source and the sink application
#   ftt             = forward trip time statistics at the sink
#   node stats      = mac_tx  : transmissions handed down to the radio
#                     mac_rx  : packets received from the radio and kept
#                               (this modem was the destination)
#                     up_rx   : packets delivered by the IP layer down to
#                               the MAC (traffic generated or forwarded)
#                     q_final : residual packets in the MAC queue at stop
# A residual q_final indicates saturation, not truncation: the drain
# margin covers normal traffic conditions.
proc finish {} {
    global ns opt cbr mac

    set sent     [$cbr($opt(sender_id),$opt(receiver_id)) getsentpkts]
    set received [$cbr($opt(receiver_id),$opt(sender_id)) getrecvpkts]

    puts "=== METRICS ==="
    puts "sim_technology: acoustic"
    puts "sim_topology: single_hop"
    puts "sim_mac: csma_aloha_noack"
    puts "sim_node_count: $opt(nn)"
    puts "sim_modems: $opt(nn)"
    puts "sim_hop_count: 1"
    puts "sim_water_hops: 1"
    puts "sim_distance_m: $opt(distance)"
    puts "sim_hop_length_m: $opt(distance)"
    puts "sim_start_s: $opt(starttime)"
    puts "sim_stop_s: $opt(stoptime)"
    puts "sim_end_s: $opt(sim_end)"
    puts "sim_packet_time_s: $opt(airtime)"
    puts "sim_airtime_s: $opt(airtime)"
    puts "sim_propagation_s: $opt(propagation_delay)"
    puts "sim_ack_mode: $opt(ack_mode)"
    puts "sim_ack_size_b: $opt(ack_size)"
    puts "sim_ack_airtime_s: $opt(ack_airtime)"
    puts "sim_rtt_estimate_s: $opt(rtt_estimate)"
    puts "sim_rtt_mac_estimate_s: $opt(rtt_mac_estimate)"
    puts "sim_listen_time_s: $opt(listen_time)"
    puts "sim_ack_timeout_s: $opt(ack_timeout)"
    puts "sim_wait_costant_s: $opt(wait_costant)"
    puts "sim_backoff_tuner: $opt(backoff_tuner)"
    puts "sim_max_tx_tries: $opt(max_tx_tries)"
    puts "sim_max_backoff_counter: $opt(max_backoff_counter)"
    puts "sim_buffer_pkts: $opt(buffer_pkts)"
    puts "sent_packets: $sent"
    puts "received_packets: $received"
    puts "ftt_mean_s: [$cbr($opt(receiver_id),$opt(sender_id)) getftt]"
    puts "ftt_std_s: [$cbr($opt(receiver_id),$opt(sender_id)) getfttstd]"
    puts "cbr_thr_bps: [$cbr($opt(receiver_id),$opt(sender_id)) getthr]"
    puts "node_stats:"
    for {set id 0} {$id < $opt(nn)} {incr id} {
        puts "  node $id: mac_tx=[$mac($id) getDataPktsTx] \
mac_rx=[$mac($id) getDataPktsRx] \
up_rx=[$mac($id) getUpLayersDataRx] \
q_final=[$mac($id) getQueueSize]"
    }
    puts "=== END ==="

    $ns flush-trace
    close $opt(tracefile)
    close $opt(cltracefile)
}

################################
# Run the simulation           #
################################

puts "Starting acoustic single-hop baseline (CSMA/ALOHA, NO-ACK)"
puts "Direct modem separation: $opt(distance) m"
$ns at [expr {$opt(sim_end) + 1.0}] "finish; $ns halt"
$ns run
