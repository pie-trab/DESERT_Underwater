#
# Single-hop acoustic reference for the 1D always-on study.
#
#   modem 0 (CBR source) ---- D metres ---- modem 1 (sink)
#
# Stack:
#   UW/CBR -> UW/UDP -> UW/StaticRouting -> UW/IP -> UW/MLL -> UW/TDMA
#          -> UW/PHYSICAL -> UnderwaterChannel
#
# The hardware values follow a SubseaPulse SUM-class link: 26 kHz carrier,
# 16 kHz bandwidth, 2.5 kbit/s, 180 dB source level, 20 W electrical TX,
# 0.4 W receive/idle.  TDMA is used only as a deterministic, collision-free
# schedule; it is the same MAC used by the optical chain, so the comparison
# does not mix MAC effects with physical-layer effects.
#
# RUNNING
# -------
# Human-readable manual copy of ../scenarios/acoustic_line.tcl: the
# simulation is identical, but the console output is a plain summary
# instead of the machine-readable EFFECTIVE/METRICS dump.
#
# Run it with named parameters (unknown keys are rejected):
#   ns acoustic_line.tcl distance=500 stoptime=60
#
# The positional form used by the Python runner is still accepted:
#   ns acoustic_line.tcl \
#       n_relays cbr_period packet_size distance depth stop_time \
#       rngstream poisson_traffic
#
# ../manual/run_simulation.sh launches sweeps of this copy with named
# parameters.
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

# TDMA timing.  Same auto-expansion rule as the optical chain.
set opt(frame_duration)     0.1       ;# s: base frame (auto-expanded below)
set opt(guard_time)         0.001     ;# s: common fixed TDMA guard
set opt(auto_frame_duration) 1
set opt(queue_size)         64        ;# packets buffered by the sender MAC
set opt(max_packet_per_slot) 1        ;# packets sent by one modem per slot

# Diagnostics and traces.
set opt(debug)              0
set opt(trace_files)        0         ;# 1=write trace files beside script
set opt(trace_prefix)       "acoustic_line"
set opt(maxinterval)        200.0     ;# s: interference history window

################################
# Optional command-line values  #
################################

# Two accepted forms:
#   1. The positional list used by the Python runner (core.py):
#        n_relays cbr_period packet_size distance depth stop_time
#        rngstream poisson_traffic
#   2. Any number of key=value pairs, as used by ../run_simulation.sh.
#      Every key must be one of the opt() names defined above.
if {$argc == 0} {
    # No arguments: run with the defaults listed above.
} elseif {[string first "=" [lindex $argv 0]] >= 0} {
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
}

# This copy is a fixed two-modem link; the structural keys below are not
# user parameters, so reject an accidental override with a clear message.
if {$opt(nn) != 2 || $opt(sender_id) != 0 || $opt(receiver_id) != 1} {
    puts "error: this scenario always uses nn=2 with nodes 0 and 1"
    exit 1
}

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

# Bit rate with an automatic unit: bit/s, kbit/s or Mbit/s.
proc fmt_rate {bps} {
    if {$bps >= 1.0e6} {
        return [format "%.4g Mbit/s" [expr {$bps / 1.0e6}]]
    } elseif {$bps >= 1.0e3} {
        return [format "%.4g kbit/s" [expr {$bps / 1.0e3}]]
    }
    return [format "%.4g bit/s" $bps]
}

proc fmt_percent {fraction} {
    return [format "%.1f %%" [expr {100.0 * $fraction}]]
}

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
load libuwtdma.so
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

# Both modems get one slot in the shared frame, identical to the optical
# chain so multi-hop scheduling behaviour is comparable.
Module/UW/TDMA set frame_duration      $opt(frame_duration)
Module/UW/TDMA set guard_time          $opt(guard_time)
Module/UW/TDMA set tot_slots           $opt(nn)
Module/UW/TDMA set fair_mode           1
Module/UW/TDMA set max_packet_per_slot $opt(max_packet_per_slot)
Module/UW/TDMA set queue_size_         $opt(queue_size)
Module/UW/TDMA set drop_old_           0   ;# drop the newly arriving packet
Module/UW/TDMA set sea_trial_          0
Module/UW/TDMA set mac2phy_delay_      [expr {1.0e-9}]
Module/UW/TDMA set debug_              $opt(debug)

# Standard underwater acoustic propagation.
MPropagation/Underwater set practicalSpreading_ $opt(spreading)
MPropagation/Underwater set debug_              $opt(debug)
MPropagation/Underwater set windspeed_          $opt(windspeed)
MPropagation/Underwater set shipping_           $opt(shipping)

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
    set mac($id)  [new Module/UW/TDMA]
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
    $mac($id) setSlotNumber $id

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

# The sink writes one line per received payload packet (creation and
# reception timestamps) to tracefile_sink.txt, should you want the full
# delay distribution; the summary below uses the CBR mean and std only.
$cbr($opt(receiver_id),$opt(sender_id)) setLogSuffix "_sink"

# Derive one TDMA slot from the complete simulated protocol packet and the
# worst-case one-hop acoustic propagation time.  CBR/UDP/IP headers are queried
# from the loaded DESERT modules rather than hand-tuned constants.
set opt(cbr_header_bytes) [$cbr(0,1) getcbrheadersize]
set opt(udp_header_bytes) [$udp(0) getudpheadersize]
set opt(ip_header_bytes)  [$ipif(0) getipheadersize]
set opt(header_bytes) [expr {$opt(cbr_header_bytes) +
    $opt(udp_header_bytes) + $opt(ip_header_bytes)}]
set opt(packet_bytes) [expr {$opt(pktsize) + $opt(header_bytes)}]
set opt(airtime) [expr {8.0 * $opt(packet_bytes) / $opt(bitrate)}]
set opt(packet_time) $opt(airtime)
set opt(propagation_delay) [expr {1.0 * $opt(distance) /
    $opt(propagation_speed)}]
set opt(slot_duration) [expr {$opt(airtime) + $opt(propagation_delay) +
    $opt(guard_time)}]
set opt(frame_duration) [expr {$opt(nn) * $opt(slot_duration)}]
for {set id 0} {$id < $opt(nn)} {incr id} {
    $mac($id) set frame_duration $opt(frame_duration)
}
set opt(sim_end) [expr {$opt(stoptime) +
    3.0 * $opt(frame_duration) + 0.5}]
# Everything the run needs is known now: print a readable summary once.
# It replaces the machine-readable EFFECTIVE/TDMA lines of the runner copy.
puts ""
puts "==================== ACOUSTIC LINK ===================="
puts "Configuration"
kv "Distance"              [format "%.6g m" $opt(distance)]
kv "Depth"                 [format "%.6g m" $opt(depth)]
kv "Bit rate"              [fmt_rate $opt(bitrate)]
kv "Carrier frequency"     [format "%.6g kHz" [expr {$opt(freq) / 1000.0}]]
kv "Bandwidth"             [format "%.6g kHz" [expr {$opt(bw) / 1000.0}]]
kv "Source level"          [format "%.6g dB re 1 uPa at 1 m" $opt(txpower)]
kv "Acquisition threshold" [format "%.6g dB" $opt(acquisition_db)]
puts ""
puts "Traffic"
kv "Payload"               "$opt(pktsize) B"
kv "On-air packet"         "$opt(packet_bytes) B (payload + headers)"
kv "Mean packet interval"  [fmt_time $opt(cbr_period)]
kv "Offered payload rate"  [fmt_rate [expr {$opt(pktsize) * 8.0 / $opt(cbr_period)}]]
kv "Traffic window"        [format "%.4g to %.4g s" $opt(starttime) $opt(stoptime)]
puts ""
puts "Frame timing"
kv "Airtime per packet"    [fmt_time $opt(airtime)]
kv "Propagation delay"     [fmt_time $opt(propagation_delay)]
kv "Guard time"            [fmt_time $opt(guard_time)]
kv "Slot duration"         [fmt_time $opt(slot_duration)]
kv "Frame duration"        [fmt_time $opt(frame_duration)]
puts "======================================================"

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

# MACs stop only after a drain margin long enough for every packet still
# queued in the source MAC to reach the sink; the runner relies on this to
# attribute every non-received packet to a counted drop (never to silent
# truncation of the experiment tail).
for {set id 0} {$id < $opt(nn)} {incr id} {
    $ns at 0.0 "$mac($id) start"
    $ns at $opt(sim_end) "$mac($id) stop"
}
$ns at $opt(starttime) "$cbr($opt(sender_id),$opt(receiver_id)) start"
$ns at $opt(stoptime)  "$cbr($opt(sender_id),$opt(receiver_id)) stop"

################################
# End-of-run summary           #
################################

# One compact, human-readable report.  The machine-readable METRICS block
# of ../scenarios/acoustic_line.tcl is gone: the Python runner keeps using
# that copy, while this one only has to be read by a person.
proc finish {} {
    global ns opt cbr mac

    set sent     [$cbr($opt(sender_id),$opt(receiver_id)) getsentpkts]
    set received [$cbr($opt(receiver_id),$opt(sender_id)) getrecvpkts]
    set delay    [$cbr($opt(receiver_id),$opt(sender_id)) getftt]
    set delay_sd [$cbr($opt(receiver_id),$opt(sender_id)) getfttstd]
    set thr      [$cbr($opt(receiver_id),$opt(sender_id)) getthr]

    # Residual MAC queues: in a healthy run the drain margin empties them.
    set queued 0
    for {set id 0} {$id < $opt(nn)} {incr id} {
        incr queued [$mac($id) get_buffer_size]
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
        kv "Delivered throughput"     [fmt_rate $thr]
    } else {
        kv "Mean end-to-end delay"    "n/a (nothing delivered)"
        kv "Delay standard deviation" "n/a"
        kv "Delivered throughput"     "0 bit/s"
    }
    kv "Packets left in queues" "$queued"
    kv "Simulation ended at"    [format "%.4g s" $opt(sim_end)]
    puts "======================================================"

    $ns flush-trace
    close $opt(tracefile)
    close $opt(cltracefile)
}

################################
# Run the simulation           #
################################

$ns at [expr {$opt(sim_end) + 1.0}] "finish; $ns halt"
$ns run
