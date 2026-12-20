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
#       cbr_period packet_size distance depth stop_time rngstream poisson_traffic \
#       [key=value ...]
#
# or any number of key=value overrides of the opt() defaults below, as used
# by run_simulation.sh (unknown keys are rejected):
#   ns acoustic_line.tcl distance=250 cbr_period=0.5
#
# The acoustic path is always a single point-to-point hop: two modems, no
# relays, and NO-ACK pure ALOHA service.
#

################################
# User-changeable parameters    #
################################

# Traffic and schedule.
set opt(starttime)          0.1       ;# s: CBR start time
set opt(stoptime)           30.0      ;# s: CBR stop time
set opt(cbr_period)         1.0       ;# s: mean inter-packet time (Poisson)
set opt(pktsize)            125       ;# byte: application payload
set opt(poisson_traffic)    1         ;# 0=periodic CBR, 1=Poisson CBR
set opt(rngstream)          1         ;# RNG substream (one per repetition)

# Topology.  Fixed point-to-point link: source modem 0 to sink modem 1.
set opt(distance)           250.0     ;# m: direct transmitter/receiver range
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
# the service rate is the PHY serialization rate.  NO-ACK mode has no
# acknowledgements, retransmissions or backoff, so those MAC parameters
# are not exposed.
set opt(hdr_size)           0         ;# byte: MAC header accounted on air
set opt(buffer_pkts)        4096      ;# packets buffered by the sender MAC
set opt(listen_time)        1.0e-6    ;# s: nominal carrier-sense window
set opt(wait_costant)       0.0       ;# s: no fixed margin on the listen window

# Diagnostics and traces.
set opt(debug)              0
set opt(trace_files)        0         ;# 1=write trace files beside script
set opt(trace_prefix)       "acoustic_line_csma"
set opt(maxinterval)        200.0     ;# s: interference history window

################################
# Optional command-line values  #
################################

# Accepted forms:
#   1. The legacy positional list:
#        cbr_period packet_size distance depth stop_time rngstream
#        poisson_traffic [key=value ...]
#   2. Any number of key=value pairs, as sent by run_simulation.sh.
#      Every key must be one of the opt() names defined above; keys that
#      are not given keep their default value from that block.
if {$argc == 0} {
    puts "Usage: ns acoustic_line.tcl cbr_period packet_size distance depth stop_time rngstream poisson_traffic \[key=value ...\]"
    puts "   or: ns acoustic_line.tcl key=value \[key=value ...\]"
    exit 1
}
if {[string first "=" [lindex $argv 0]] >= 0} {
    foreach item $argv {
        set eq [string first "=" $item]
        if {$eq <= 0} {
            puts "error: expected key=value, got \"$item\""
            exit 1
        }
        set key   [string range $item 0 [expr {$eq - 1}]]
        set value [string range $item [expr {$eq + 1}] end]
        if {![info exists opt($key)]} {
            puts "error: unknown parameter \"$key\" in \"$item\""
            puts "       use one of the opt() names defined at the top of this file"
            exit 1
        }
        set opt($key) $value
    }
} else {
    if {$argc < 7} {
        puts "Usage: ns acoustic_line.tcl cbr_period packet_size distance depth stop_time rngstream poisson_traffic \[key=value ...\]"
        exit 1
    }
    set opt(cbr_period)      [lindex $argv 0]
    set opt(pktsize)         [lindex $argv 1]
    set opt(distance)        [lindex $argv 2]
    set opt(depth)           [lindex $argv 3]
    set opt(stoptime)        [lindex $argv 4]
    set opt(rngstream)       [lindex $argv 5]
    set opt(poisson_traffic) [lindex $argv 6]
    if {$argc > 7} {
        foreach item [lrange $argv 7 end] {
            set eq [string first "=" $item]
            if {$eq <= 0} {
                puts "error: expected key=value after the positional list, got \"$item\""
                exit 1
            }
            set key   [string range $item 0 [expr {$eq - 1}]]
            set value [string range $item [expr {$eq + 1}] end]
            if {![info exists opt($key)]} {
                puts "error: unknown parameter \"$key\" in \"$item\""
                puts "       use one of the opt() names defined at the top of this file"
                exit 1
            }
            set opt($key) $value
        }
    }
}

# Fixed point-to-point topology (not user-overridable: no relays exist in
# the acoustic scenario).
set opt(nn)            2
set opt(sender_id)     0
set opt(receiver_id)   1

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

# The packet airtime derives from the complete simulated protocol packet
# as it is serialized by the PHY, so the header sizes are queried from the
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
set probe_udp [new Module/UW/UDP]
set probe_ip  [new Module/UW/IP]
set opt(udp_header_bytes) [$probe_udp getudpheadersize]
set opt(ip_header_bytes)  [$probe_ip  getipheadersize]
set opt(header_bytes_onair) [expr {$opt(udp_header_bytes) +
    $opt(ip_header_bytes)}]
set opt(packet_bytes) [expr {$opt(pktsize) + $opt(header_bytes_onair)}]

set opt(airtime) [expr {8.0 * $opt(packet_bytes) / $opt(bitrate)}]
set opt(propagation_delay) [expr {$opt(distance) /
    $opt(propagation_speed)}]

# CSMA/ALOHA class defaults, read at instance construction.  NO-ACK mode
# is fixed below with setNoAckMode; max_tx_tries_ is pinned to one so the
# MAC performs a single transmission per packet.
Module/UW/CSMA_ALOHA set HDR_size_            $opt(hdr_size)
Module/UW/CSMA_ALOHA set max_tx_tries_        1
Module/UW/CSMA_ALOHA set wait_costant_        $opt(wait_costant)
Module/UW/CSMA_ALOHA set max_payload_         $opt(pktsize)
Module/UW/CSMA_ALOHA set buffer_pkts_         $opt(buffer_pkts)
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

# The sink writes one line per received payload packet.  The report reads
# it for the delivered throughput; the CBR summary itself exposes only
# mean and standard deviation.  Remember where this run's trace entries
# begin, because the CBR module appends to tracefile_sink.txt.
set opt(sink_trace_offset) 0
if {[file exists "tracefile_sink.txt"]} {
    set opt(sink_trace_offset) [file size "tracefile_sink.txt"]
}
$cbr($opt(receiver_id),$opt(sender_id)) setLogSuffix "_sink"

# sim_end stops the run only after the last packet has drained: twenty
# serializations plus one propagation from stoptime, plus headroom.  The
# wider margin lets the Poisson queue built near capacity drain after the
# application stops, so a packet still waiting is saturation behaviour,
# never a silent truncation of the tail.
set opt(sim_end) [expr {$opt(stoptime) +
    20.0 * $opt(airtime) + $opt(propagation_delay) + 0.5}]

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
# Human-readable reporting     #
################################

# Two-column "label ....... value" line.  The dots keep the values
# aligned so a run can be scanned quickly.
proc kv {label value} {
    set dots [string repeat "." [expr {max(1, 32 - [string length $label])}]]
    puts "  $label $dots $value"
}

# Duration with an automatic unit: ns, us, ms or s.
proc fmt_time {seconds} {
    if {$seconds < 1.0e-6} {
        return [format "%.3g ns" [expr {$seconds * 1.0e9}]]
    } elseif {$seconds < 1.0e-3} {
        return [format "%.3g us" [expr {$seconds * 1.0e6}]]
    } elseif {$seconds < 1.0} {
        return [format "%.4g ms" [expr {$seconds * 1.0e3}]]
    }
    return [format "%.4g s" $seconds]
}

# Bit rate with an automatic unit, followed by the byte-oriented
# equivalent (1 MB/s = 8 Mbit/s), because link speed is often quoted
# in MB/s.
proc fmt_rate {bps} {
    if {$bps >= 1.0e6} {
        set rate [format "%.4g Mbit/s" [expr {$bps / 1.0e6}]]
    } elseif {$bps >= 1.0e3} {
        set rate [format "%.4g kbit/s" [expr {$bps / 1.0e3}]]
    } else {
        set rate [format "%.4g bit/s" $bps]
    }
    return [format "%s (%.3g MB/s)" $rate [expr {$bps / 8.0e6}]]
}

proc fmt_percent {fraction} {
    return [format "%.1f %%" [expr {100.0 * $fraction}]]
}

################################
# End-of-run report            #
################################

# One compact, human-readable report in the same style as
# optical_line.tcl.  The acoustic link is a single point-to-point hop in
# NO-ACK mode, so there are no relay hops, acknowledgements or backoffs to
# report.
proc finish {} {
    global ns opt cbr mac

    set sent     [$cbr($opt(sender_id),$opt(receiver_id)) getsentpkts]
    set received [$cbr($opt(receiver_id),$opt(sender_id)) getrecvpkts]
    set delay    [$cbr($opt(receiver_id),$opt(sender_id)) getftt]
    set delay_sd [$cbr($opt(receiver_id),$opt(sender_id)) getfttstd]

    # Measure delivered throughput over the actual transfer interval:
    # application start through the final packet's arrival at the sink.
    # getthr() divides by NOW - first_pkt_recvd_time; NOW here is the
    # scheduled finish time, which can be far beyond the last delivery.
    # Read this run's sink trace instead.
    set last_rx ""
    set received_bytes 0.0
    if {[file exists "tracefile_sink.txt"]} {
        set sink_trace [open "tracefile_sink.txt" r]
        seek $sink_trace $opt(sink_trace_offset) start
        while {[gets $sink_trace line] >= 0} {
            set fields [split $line]
            if {[llength $fields] < 6} {
                continue
            }
            set rx_time [lindex $fields 0]
            set pkt_bytes [lindex $fields 5]
            if {![string is double -strict $rx_time] ||
                ![string is double -strict $pkt_bytes]} {
                continue
            }
            set last_rx $rx_time
            set received_bytes [expr {$received_bytes + $pkt_bytes}]
        }
        close $sink_trace
        if {$last_rx ne "" && $last_rx > $opt(starttime)} {
            set thr [expr {$received_bytes * 8.0 / ($last_rx - $opt(starttime))}]
        } else {
            set thr 0.0
        }
    } else {
        set thr [$cbr($opt(receiver_id),$opt(sender_id)) getthr]
    }

    set queued 0
    for {set id 0} {$id < $opt(nn)} {incr id} {
        incr queued [$mac($id) getQueueSize]
    }

    puts ""
    puts "Results"
    kv "Packets sent"     "$sent"
    kv "Packets received" "$received"
    if {$sent > 0} {
        kv "Delivery ratio" \
            [fmt_percent [expr {double($received) / $sent}]]
    } else {
        kv "Delivery ratio" "n/a (no packets sent)"
    }
    if {$received > 0} {
        kv "Mean end-to-end delay"    [fmt_time $delay]
        kv "Delay standard deviation" [fmt_time $delay_sd]
        kv "Delivered throughput"      [fmt_rate $thr]
    } else {
        kv "Mean end-to-end delay"    "n/a (nothing delivered)"
        kv "Delay standard deviation" "n/a"
        kv "Delivered throughput"     "0 bit/s (0 MB/s)"
    }
    kv "Packets left in queues" "$queued"
    kv "Simulation ended at"    [format "%.4g s" $opt(sim_end)]

    # Single-hop delivery: the source MAC was handed `fwd` packets by the
    # IP layer and the sink MAC ACCEPTED `acc`; a gap between the two is
    # real loss (collision, PHY corruption or a packet still queued).
    puts ""
    puts "Per-hop delivery"
    set fwd [$mac($opt(sender_id)) getUpLayersDataRx]
    set acc [$mac($opt(receiver_id)) getDataPktsRx]
    set tx  [$mac($opt(sender_id)) getDataPktsTx]
    if {$acc < $fwd} {
        puts [format "  hop 1: %d of %d forwarded packets delivered \
(%d MAC transmissions)" $acc $fwd $tx]
    } else {
        puts "  every hop delivered every forwarded packet"
    }
    puts "======================================================"
    puts "wait_costant: $opt(wait_costant)"
    puts "listen_time: $opt(listen_time)"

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
