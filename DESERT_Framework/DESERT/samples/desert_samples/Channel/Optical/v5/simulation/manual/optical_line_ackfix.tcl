#
# N-hop underwater optical chain with dual-modem relay boxes, CSMA/ALOHA MAC.
#
#   source -> [ relay 1 ] -> ... -> [ relay N-1 ] -> sink
#
# Each relay is ONE DESERT M_Node with two optical heads: an upstream-facing
# receiver and a downstream-facing transmitter.  The two heads share one IP
# address and one static route, so the relay performs ordinary store-and-
# forward IP forwarding.  A chain with N water hops uses exactly 2N optical
# modems: one at the source, two per intermediate relay, one at the sink.
#
# MAC: Module/UW/CSMA_ALOHA (replaces the TDMA schedule of the earlier
# generations).  Every transmitting head senses the channel for a random
# listen window, transmits when it hears nothing, waits for the receiving
# head's MAC acknowledgement and retries with an exponentially growing
# backoff when the acknowledgement is missing.  All protocol timings are
# derived from the optical packet airtime and the one-hop propagation delay,
# never from the stock DESERT defaults (listen 0.5 s, ACK timeout 5 s,
# wait constant 0.1 s), which are acoustic-scale and would bury the
# 10 Mbit/s optical PHY under milliseconds of invented delay.
#
# HOW A PACKET CROSSES ONE RELAY (receiving head -> transmitting head)
# -------------------------------------------------------------------
# The two heads of a relay box are colocated: there is no optical link
# and no water gap between them.  A packet handed from the upstream
# (receive) head to the downstream (transmit) head travels only through
# the node's internal module stack, in seven steps:
#
#   1. WATER IN: the previous node transmits after its listen window
#      expires with a quiet channel.  The one shared optical channel
#      offers the packet to every PHY; each PHY computes its own
#      received power through its private propagation object
#      (finite-aperture Beer-Lambert with fixed c) and its threshold
#      model decides whether it arrives corrupted.
#   2. MAC FILTER: every CSMA MAC compares the packet's MAC destination
#      with its own address.  Only the relay's UP head matches (the
#      previous node addressed the packet to this relay's ingress MAC),
#      so only its MAC accepts the packet (its "rx" counter) and sends
#      it up; every other modem silently frees the packet.
#   3. UP THROUGH THE STACK: MLL_UP passes the packet up untouched; the
#      MULTI_DESTINATION controller forwards everything coming from
#      below up to the shared IP layer.
#   4. ROUTING TURNAROUND: the IP layer sees that the packet's next hop
#      is this node but its final destination is not, and hands it up
#      to StaticRouting.  StaticRouting looks the final destination up
#      in its one-entry table, stamps the next-hop IP of the following
#      relay (or the sink), flips the direction and sends it back down.
#   5. DOWN THROUGH THE CONTROLLER: a downward packet reaching the
#      MULTI_DESTINATION controller is forced onto the DOWN branch
#      (manual switch mode, wired with setManualLowerlId below).
#   6. NEXT-HOP TRANSLATION: MLL_DOWN resolves the next-hop IP into the
#      next node's ingress MAC through its ARP table (filled in the
#      loop below) and hands the packet to the DOWN head's MAC
#      (counted as the down head's "up_rx").
#   7. WATER OUT: the DOWN head's CSMA MAC senses the channel for its
#      random listen window, transmits when the channel is quiet and
#      retransmits with growing backoff until the next node's UP head
#      acknowledges (the down head's "tx" counter).
#
# Steps 2-6 cost no airtime: the intra-box hand-off is in-memory stack
# traffic with zero simulated delay.  The only real scheduling costs are
# step 7's listen window, the acknowledgement turnaround and, on a
# busy channel, the backoff.  Unlike the old TDMA frame there is no
# fixed cycle time: an idle chain forwards one packet in about
# listen + airtime + ACK per hop, and the chain-wide service ceiling is
# the inverse of that cycle instead of the TDMA frame duration.
#
# The two heads of one relay box can now be active at the same instant
# (the DOWN head may transmit while the UP head receives or
# acknowledges).  When that happens the plain optical model sees the
# interference at distance zero, the overlapped reception is corrupted
# and the missing acknowledgement makes the sender back off and retry:
# the collision cost is paid as airtime and delay, not as a TDMA slot
# that is reserved whether the chain is busy or idle.  Duplicated data
# deliveries (DATA arrives, ACK is lost) are dropped by the sink CBR's
# sequence-number filter, so they waste airtime but never inflate PDR.
#
# Hardware anchors: Hydromea LUMA X-UV, 395 nm, 60 degree full cone
# (+/-30 degrees), 10 Mbit/s PHY, 2-17 W electrical transmit draw and 2 W
# receive draw. `opt(phy_launch_power)` is an effective optical launch-power
# parameter for the DESERT link budget, calibrated to the 50 m pure-sea
# range; it is not the modem's electrical consumption or a measured LED
# optical output.
#
# RUNNING
# -------
#   ns optical_line.tcl \
#       n_relays cbr_period packet_size hop_length depth stop_time \
#       rngstream poisson_traffic water_c effective_phy_launch_power \
#       [ack_mode] [key=value ...]
#
# or any number of key=value overrides of the opt() defaults below, as used
# by ../run_sim.sh (unknown keys are rejected):
#   ns optical_line.tcl water_c=0.32 n_relays=2 ack_mode=0
#
# n_relays = N - 1.  The runner derives hop_length = D / N.  hop_length
# is the WATER hop between neighbouring physical nodes; the two heads
# inside one relay box sit at the same position, so the intra-box
# distance is zero.
#
# ack_mode: 1 (default) runs the full CSMA/ALOHA acknowledgement and
# backoff machinery; 0 degenerates to a listen-spaced pure ALOHA
# without retransmissions.  The "correct backoff time" of this study is
# an ACK-mode property: in NO_ACK mode the MAC never schedules a
# backoff timer at all.
#

################################
# User-changeable parameters    #
################################

# Traffic and schedule.  Only the source runs an application: it emits
# one packet per cbr_period on average (exponential gaps when
# poisson_traffic = 1) between starttime and stoptime.
set opt(starttime)          0.1       ;# s: sender application start time
set opt(stoptime)           30.0      ;# s: sender application stop time
set opt(cbr_period)         1.0       ;# s: mean inter-packet time (Poisson)
set opt(pktsize)            125       ;# byte: application payload
set opt(poisson_traffic)    1         ;# 0=periodic CBR, 1=Poisson CBR
set opt(rngstream)          1         ;# RNG substream (one per repetition)

# Topology.  n_relays is the number of relay BOXES, not modem nodes.
set opt(n_relays)           1         ;# relay boxes with two heads each
set opt(hop_length)         50.0      ;# m: distance between physical nodes
set opt(depth)              -10.0     ;# m: shared depth of every modem

# Water channel.  c(395 nm) = a + b in 1/m.  Representative profiles:
# 0.05 pure sea, 0.10 clear ocean, 0.32 coastal, 1.64 turbid harbor.
set opt(water_c)            0.05      ;# 1/m: extinction coefficient

# Optical physical-layer parameters (LUMA X-UV class).
set opt(freq)               7.59e14       ;# Hz: 395 nm near-UV carrier
set opt(bw)                 10000000      ;# Hz: signal bandwidth
set opt(bitrate)            10000000      ;# bit/s
set opt(phy_launch_power)   0.8           ;# effective PHY parameter, not electrical draw
set opt(acq_threshold_db)   15.0          ;# dB: acquisition threshold
set opt(theta)              0.524         ;# rad: 30 degree beam half-angle
set opt(id)                 1.0e-9        ;# A: photodiode dark current
set opt(il)                 1.0e-6        ;# A: ambient background photocurrent
set opt(shunt_resistance)   1.49e9        ;# ohm: receiver shunt resistance
set opt(sensitivity)        0.26          ;# A/W: photodiode sensitivity
set opt(temperature)        313.15        ;# K: receiver temperature
set opt(rx_area)            330.06e-6     ;# m^2: receiver aperture area
set opt(tx_area)            36e-6         ;# m^2: transmitter aperture area

# CSMA/ALOHA parameters.  The four "" values below are DERIVED from the
# packet airtime and the one-hop propagation delay once the header sizes
# are known; set them explicitly to override the derivation (e.g. to
# reproduce the stock acoustic-scale timings; see presets.yaml).
set opt(ack_mode)           0         ;# 1=CSMA with ACK+backoff, 0=pure ALOHA
set opt(ack_size)           10        ;# byte: MAC acknowledgement size
set opt(hdr_size)           0         ;# byte: MAC header accounted on air
set opt(max_tx_tries)       5         ;# attempts per packet before MAC drop
set opt(alpha)             0.8       ;# RTT smoothing of the adaptive ACK timeout
set opt(max_backoff_counter) 4       ;# caps the exponential backoff at 2^4
set opt(buffer_pkts)        4096      ;# packets a modem buffers while waiting
set opt(listen_time)        ""        ;# s: max carrier-sense window ("" = derive)
set opt(ack_timeout)        ""        ;# s: initial ACK wait ("" = derive)
set opt(wait_costant)       ""        ;# s: fixed margin on listen and ACK wait ("" = derive)
set opt(backoff_tuner)      ""        ;# backoff scale factor ("" = derive)

# Diagnostics and traces.  Module-level .tr/.cltr output is off by
# default; the per-packet sink delay trace used by the runner is a
# separate CBR-level file enabled further below.
set opt(verbose)            1
set opt(debug)              0
set opt(trace_files)        0
set opt(trace_prefix)       "multi_hop_optical_csma"
set opt(maxinterval)        1.0           ;# s: MIV interference memory at each PHY

################################
# Optional command-line values  #
################################

# Accepted forms:
#   1. The legacy positional list used by the Python runner (core.py):
#        n_relays cbr_period packet_size hop_length depth stop_time
#        rngstream poisson_traffic water_c effective_phy_launch_power
#        [ack_mode]
#      Any further arguments must be key=value pairs.
#   2. Any number of key=value pairs, as sent by ../run_sim.sh.  Every key
#      must be one of the opt() names defined above; keys that are not
#      given keep their default value from that block.
if {$argc == 0} {
    puts "Usage: ns optical_line.tcl n_relays cbr_period packet_size hop_length depth stop_time rngstream poisson_traffic water_c effective_phy_launch_power \[ack_mode\] \[key=value ...\]"
    puts "   or: ns optical_line.tcl key=value \[key=value ...\]"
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
    set n_positional 0
} else {
    if {$argc < 10} {
        puts "Usage: ns optical_line.tcl n_relays cbr_period packet_size hop_length depth stop_time rngstream poisson_traffic water_c effective_phy_launch_power \[ack_mode\] \[key=value ...\]"
        exit 1
    }
    set n_positional [expr {$argc < 11 ? $argc : 11}]
    set opt(n_relays)         [lindex $argv 0]
    set opt(cbr_period)       [lindex $argv 1]
    set opt(pktsize)          [lindex $argv 2]
    set opt(hop_length)       [lindex $argv 3]
    set opt(depth)            [lindex $argv 4]
    set opt(stoptime)         [lindex $argv 5]
    set opt(rngstream)        [lindex $argv 6]
    set opt(poisson_traffic)  [lindex $argv 7]
    set opt(water_c)          [lindex $argv 8]
    set opt(phy_launch_power) [lindex $argv 9]
    # set opt(wait_costant)       0.00001 
    if {$n_positional >= 11} {
        set opt(ack_mode)     [lindex $argv 10]
    }
    if {$argc > $n_positional} {
        foreach item [lrange $argv $n_positional end] {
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

if {$opt(ack_mode) != 0 && $opt(ack_mode) != 1} {
    puts "error: ack_mode must be 0 (pure ALOHA) or 1 (CSMA with ACK and backoff), got \"$opt(ack_mode)\""
    exit 1
}

# Derived topology counts.
#   nn         physical M_Nodes on the line: source + n_relays boxes + sink.
#   n_modems   optical heads: 1 at the source + 2 per box + 1 at the sink.
#   n_hops     water hops = nn - 1 = N.
#   Node IPs are "node_id + 1" and are carried as a single octet by
#   UWIP/StaticRouting (values validated in 1..255), which bounds any
#   chain this scenario can express at N = 254 water hops.
set opt(nn)            [expr {$opt(n_relays) + 2}]
set opt(n_modems)      [expr {2 * $opt(n_relays) + 2}]
set opt(sender_id)     0
set opt(receiver_id)   [expr {$opt(nn) - 1}]
set opt(n_hops)        [expr {$opt(nn) - 1}]

# Unique MAC addresses: 1 = source, 2i/2i+1 = relay i's up/down head,
# 2n+2 = sink.  A node's *ingress* MAC is the head that receives for it:
# relay i's up head (2i) and the sink's up head (2n+2).  Transmitting MLLs
# target the ingress MAC, so every packet lands on the receiving head and
# is filtered out by every other modem's MAC.
proc ingressMac {id} {
    global opt
    if {$id == 0} {
        return 1
    } elseif {$id == $opt(receiver_id)} {
        return [expr {2 * $opt(n_relays) + 2}]
    } else {
        return [expr {2 * $id}]
    }
}

################################
# DESERT library loading       #
################################

# One library per stack layer: Miracle core and movement, IP and static
# routing, the MLL IP-to-MAC glue, UDP/CBR applications, the CSMA/ALOHA
# MAC, the emulated optical channel/propagation/PHY, and the
# MULTI_DESTINATION controller used by the dual-head relays.
load libMiracle.so
load libMiracleBasicMovement.so
load libuwip.so
load libuwstaticrouting.so
load libmphy.so
load libmmac.so
load libuwmmac_clmsgs.so
load libuwmll.so
load libuwudp.so
load libuwcbr.so
load libuwcsmaaloha.so
load libuwem_channel.so
load libuwoptical_propagation.so
load libuwoptical_channel.so
load libuwoptical_phy.so
load libuwmulti_destination.so
# Data-quality workaround: libuwopticalbeampattern is
# loaded even in plain mode because DESERT's packet-header binding order
# otherwise lets another module overwrite hdr_uwcbr::sn with a per-transmission
# counter.  The plain optical PHY is still the one instantiated below.
load libuwopticalbeampattern.so

################################
# Simulator and random streams #
################################

# Advancing rngstream substreams gives every repetition an independent
# RNG stream, so different seeds never reuse the same Poisson arrivals
# (or the same CSMA listen windows and backoff draws).
set ns [new Simulator]
$ns use-Miracle

global defaultRNG
for {set k 0} {$k < $opt(rngstream)} {incr k} {
    $defaultRNG next-substream
}

################################
# Trace files                  #
################################

# Off by default (/dev/null): the run stays lean and the runner reads its
# numbers from the METRICS block; the sink's per-packet CBR trace is
# separate and always written (tracefile_enabler_ / setLogSuffix below).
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

# Class-level defaults set before any instance exists; evnery CBR and
# optical PHY created below inherits them.
Module/UW/CBR set packetSize_         $opt(pktsize)
Module/UW/CBR set period_             $opt(cbr_period)
Module/UW/CBR set PoissonTraffic_     $opt(poisson_traffic)
Module/UW/CBR set tracefile_enabler_  1
Module/UW/CBR set debug_              $opt(debug)

# The CSMA/ALOHA timings must be derived from the COMPLETE simulated
# protocol packet as it is serialized by the PHY, so the header sizes
# are queried from the loaded DESERT modules rather than hand-tuned
# constants.  One throwaway instance per header-bearing class is
# created for the query; the instances are never connected to a node
# and never started.
#
# On-air accounting note (measured on the acoustic link: a 125 B
# payload serializes as 0.4128 s at 2.5 kbit/s = 129 B on air): the
# CBR module sets ch->size() = packetSize_ directly, so the conceptual
# CBR header is already included in the payload size; only the UDP
# (2 B: sport, dport) and IP (2 B: saddr, daddr) modules ADD their
# struct sizes on the way down.  The true on-air packet is therefore
# pktsize + udp_header + ip_header, and that is what the airtime and
# every CSMA timing below are scaled to.  (The earlier TDMA
# generations counted pktsize + 16 B for the frame; the 12 B difference
# was absorbed by the 1 ms slot guard there, but the CSMA timings must
# match the real serialization exactly.)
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

# Airtime and propagation delay: the two physical quantities every CSMA
# timing below is scaled to.
set opt(airtime) [expr {8.0 * $opt(packet_bytes) / $opt(bitrate)}]
# ACK airtime exists only in ACK mode: with ack_mode = 0 the MAC runs
# in NO_ACK mode (setNoAckMode), never transmits an ACK and never waits
# for one, so the ACK flight time must not leak into the RTT-derived
# timings (in particular wait_costant, which is added to every listen
# window even in NO_ACK mode).
if {$opt(ack_mode)} {
    set opt(ack_airtime) [expr {8.0 * $opt(ack_size) / $opt(bitrate)}]
} else {
    set opt(ack_airtime) 0.0
}
set opt(propagation_speed) 225000000.0
set opt(propagation_delay) [expr {$opt(hop_length) /
    $opt(propagation_speed)}]

# Two distinct round-trip quantities drive the CSMA timings.  In both,
# ack_airtime is the ACK serialization time in ACK mode and 0 in NO_ACK
# mode:
#
#   rtt_estimate     = 2 * propagation_delay + ack_airtime
#     The ACK FLIGHT time: what the sender still has to wait AFTER its
#     DATA airtime has elapsed on air.  This is the safety margin the
#     MAC needs on every acknowledgement wait.  In NO_ACK mode it
#     reduces to the pure round-trip propagation delay.
#
#   rtt_mac_estimate = airtime + 2 * propagation_delay + ack_airtime
#     What the MAC ITSELF measures as RTT: updateAckTimeout samples
#     NOW - start_tx_time from the START of the DATA transmission, so
#     the smoothed RTT converges to the full DATA + ACK round trip.
#     The adaptive ACK_timeout (and therefore the backoff formula,
#     which is scaled by ACK_timeout) follows this quantity, so the
#     backoff tuner must be normalized to it as well.  In NO_ACK mode
#     it reduces to airtime + 2 * propagation_delay (the ACK-related
#     values are not used by the NO_ACK branch of the MAC).
set opt(rtt_estimate) [expr {2.0 * $opt(propagation_delay) +
    $opt(ack_airtime)}]
set opt(rtt_mac_estimate) [expr {$opt(airtime) +
    2.0 * $opt(propagation_delay) + $opt(ack_airtime)}]

# DERIVED CSMA/ALOHA TIMINGS (overridden by any explicit key=value).
#
#   wait_costant  = rtt_estimate
#     Fixed safety margin added by the MAC to every listen window and
#     (twice) to every ACK wait.  In ACK mode, without it the MAC's
#     ADAPTIVE ACK timeout (ACK_timeout = smoothed RTT, which starts
#     from zero) would time out every acknowledgement: the smoothed
#     RTT only approaches the real RTT after a few dozen ACKs, and
#     each sample is taken only when an ACK lands inside an active
#     wait, which a marginless timeout would make impossible.  With
#     the margin the first ACKs are captured, the smoothed RTT
#     converges and the margin stays as a permanent guard for
#     scheduler jitter.  In NO_ACK mode ack_airtime is 0, so this is
#     simply the round-trip propagation guard on the listen window.
#
#   ack_timeout    = rtt_mac_estimate
#     Initial ACK wait, replaced by the smoothed RTT after the first
#     acknowledgement.  Starting it at the converged value keeps the
#     first packets' behaviour identical to the steady state.  Only
#     used in ACK mode (no ACK wait exists in NO_ACK mode).
#
#   listen_time    = 2 * airtime + 4 * propagation_delay
#     Maximum carrier-sense window.  A pending head draws a uniform
#     listen in [0, listen_time] (mean: one DATA airtime), long enough
#     to catch any neighbour DATA + ACK exchange that starts during it
#     and short enough to keep the chain pipeline well below one
#     packet time per hop of invented delay.
#
#   backoff_tuner  = airtime / rtt_mac_estimate
#     The MAC draws backoff = tuner * U(0,1) * 2 * ACK_timeout * 2^c
#     with c the retry stage and ACK_timeout the (adaptive) smoothed
#     RTT, which converges to rtt_mac_estimate.  This tuner therefore
#     makes the mean stage-0 backoff one DATA airtime (the classic
#     "one packet time" contention window) and doubles it at every
#     further stage up to 2^max_backoff_counter.  With the stock
#     acoustic defaults (tuner 1, ACK timeout 5 s) the same formula
#     produces backoffs of seconds to minutes; that is the TDMA-like
#     delay ceiling this study exists to remove.
if {$opt(wait_costant) eq ""} {
    set opt(wait_costant) $opt(rtt_estimate)
}
if {$opt(ack_timeout) eq ""} {
    set opt(ack_timeout) $opt(rtt_mac_estimate)
}
if {$opt(listen_time) eq ""} {
    set opt(listen_time) [expr {2.0 * $opt(airtime) +
        4.0 * $opt(propagation_delay)}]
}
if {$opt(backoff_tuner) eq ""} {
    set opt(backoff_tuner) [expr {$opt(airtime) / $opt(rtt_mac_estimate)}]
}

# Push the derived values into the class defaults.  These MUST be set
# before the first MAC instance is created: the C++ binds are read at
# construction time and the MAC exposes no per-instance setters.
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

# Optical PHY link budget.  TxPower_ is the effective launch-power
# parameter of the header comment; the 2-17 W electrical draw plays no
# role inside the simulator and is accounted for in post-processing.
Module/UW/OPTICAL/PHY set TxPower_                 $opt(phy_launch_power)
Module/UW/OPTICAL/PHY set BitRate_                 $opt(bitrate)
Module/UW/OPTICAL/PHY set AcquisitionThreshold_dB_ $opt(acq_threshold_db)
Module/UW/OPTICAL/PHY set Id_                      $opt(id)
Module/UW/OPTICAL/PHY set Il_                      $opt(il)
Module/UW/OPTICAL/PHY set R_                       $opt(shunt_resistance)
Module/UW/OPTICAL/PHY set S_                       $opt(sensitivity)
Module/UW/OPTICAL/PHY set T_                       $opt(temperature)
Module/UW/OPTICAL/PHY set Ar_                      $opt(rx_area)
Module/UW/OPTICAL/PHY set debug_                   $opt(debug)

# One shared optical channel for the whole chain: every PHY hears every
# transmission.  Two facts keep that harmless at low load: the MAC
# destination filter drops packets heard by non-destined modems, and the
# CSMA listen/backoff spacing makes full overlaps rare and recovered by
# ACK retries.  All PHYs share one rectangular spectral mask
# (395 nm, 10 MHz), so any time overlap is full-band interference and
# the optical threshold model marks the overlapped reception corrupted.
set channel [new Module/UW/Optical/Channel]
set data_mask [new MSpectralMask/Rect]
$data_mask setFreq      $opt(freq)
$data_mask setBandwidth $opt(bw)

################################
# Node-construction procedures #
################################

# Create one optical modem head (layer 2 MAC + layer 1 PHY) below an
# already-created MLL.  A head is a full, independently addressed modem:
# its own CSMA/ALOHA MAC (address + acknowledgement mode), its own
# optical PHY, its own receiving-side propagation object and its own
# interference memory.  A relay box is two of these glued to one shared
# IP stack; an endpoint has a single head.
proc addOpticalHead {node_id face mac_addr} {
    global ns channel opt node mac phy propagation interf_data data_mask

    set mac($node_id,$face) [new Module/UW/CSMA_ALOHA]
    set phy($node_id,$face) [new Module/UW/OPTICAL/PHY]
    $node($node_id) addModule 2 $mac($node_id,$face) 1 "MAC"
    $node($node_id) addModule 1 $phy($node_id,$face) 1 "PHY"
    $node($node_id) setConnection $mac($node_id,$face) $phy($node_id,$face) 1
    $node($node_id) addToChannel $channel $phy($node_id,$face) 1

    # Propagation object dedicated to this head.  DESERT computes
    # received power at the receiver, so every head owns a copy of
    # the same analytic fixed-c water model.  The two heads of a relay are
    # colocated, so there is no synthetic intra-relay water gap.
    set propagation($node_id,$face) [new Module/UW/OPTICAL/Propagation]
    $propagation($node_id,$face) setAr    $opt(rx_area)
    $propagation($node_id,$face) setAt    $opt(tx_area)
    $propagation($node_id,$face) setTheta $opt(theta)
    $propagation($node_id,$face) setC    $opt(water_c)
    $propagation($node_id,$face) setFixedC
    $propagation($node_id,$face) set debug_ $opt(debug)
    $phy($node_id,$face) setPropagation $propagation($node_id,$face)

    # Interference engine: MIV keeps a maxinterval-seconds memory of
    # concurrent signals at this PHY to evaluate SINR.  With the optical
    # threshold model any concurrent energy corrupts an ongoing
    # reception; the CSMA backoff and retransmission machinery is what
    # turns those corruptions into recovered packets.
    set interf_data($node_id,$face) [new MInterference/MIV]
    $interf_data($node_id,$face) set maxinterval_ $opt(maxinterval)
    $interf_data($node_id,$face) set debug_ $opt(debug)
    $phy($node_id,$face) setInterference $interf_data($node_id,$face)
    $phy($node_id,$face) setSpectralMask $data_mask

    # Identity and acknowledgement mode: the MAC address is what
    # upstream neighbours target (the ingress MAC); the mode is either
    # the full ACK+backoff CSMA or the pure listen-spaced ALOHA.
    $mac($node_id,$face) setMacAddr $mac_addr
    if {$opt(ack_mode)} {
        puts "Ack mode activated"
        $mac($node_id,$face) setAckMode
    } else {
        puts "Ack mode not activated"
        $mac($node_id,$face) setNoAckMode
    }
    $mac($node_id,$face) initialize
}

# Standard single-head endpoint.  Stack layers, top to bottom (data only
# flows between adjacent layers): 8 CBR, 7 UDP, 6 StaticRouting, 5 IP,
# 3 MLL, 2 MAC, 1 PHY.  "face" names the single head: "down"
# (transmitting) at the source, "up" (receiving) at the sink.  Only
# endpoints run applications; the sink's CBR exists so its UDP has a
# port to receive on, and is never started.
proc createEndpoint {node_id face mac_addr} {
    global ns channel opt node cbr udp ipr ipif mll mac phy
    global propagation interf_data data_mask portnum

    set node($node_id) [$ns create-M_Node $opt(tracefile) $opt(cltracefile)]
    set cbr($node_id)  [new Module/UW/CBR]
    set udp($node_id)  [new Module/UW/UDP]
    set ipr($node_id)  [new Module/UW/StaticRouting]
    set ipif($node_id) [new Module/UW/IP]
    set mll($node_id)  [new Module/UW/MLL]

    $node($node_id) addModule 8 $cbr($node_id)  1 "CBR"
    $node($node_id) addModule 7 $udp($node_id)  1 "UDP"
    $node($node_id) addModule 6 $ipr($node_id)  1 "IPR"
    $node($node_id) addModule 5 $ipif($node_id) 1 "IPF"
    $node($node_id) addModule 3 $mll($node_id)  1 "MLL"
    addOpticalHead $node_id $face $mac_addr

    # Stack plumbing top-down: app -> transport -> routing -> IP -> MLL
    # -> head.  StaticRouting sits between UDP and IP so it can stamp the
    # next-hop IP on every downward packet.
    set portnum($node_id) [$udp($node_id) assignPort $cbr($node_id)]
    $node($node_id) setConnection $cbr($node_id) $udp($node_id) 0
    $node($node_id) setConnection $udp($node_id) $ipr($node_id) 1
    $node($node_id) setConnection $ipr($node_id) $ipif($node_id) 1
    $node($node_id) setConnection $ipif($node_id) $mll($node_id) 1
    $node($node_id) setConnection $mll($node_id) $mac($node_id,$face) 1

    # Node IP = node_id + 1 (single octet; see the counts comment above).
    $ipif($node_id) addr [expr {$node_id + 1}]

    # Nodes sit on one horizontal line at a common depth, spaced by the
    # water hop: node i is at x = i * hop_length.
    set position($node_id) [new Position/BM]
    $node($node_id) addPosition $position($node_id)
    $position($node_id) setX_ [expr {$node_id * $opt(hop_length)}]
    $position($node_id) setY_ 0.0
    $position($node_id) setZ_ $opt(depth)
}

# Dual-head relay box: ONE physical node, ONE shared IP identity, TWO
# optical modem heads.  This is the store-and-forward heart of the chain;
# the stack from the top:
#
#   7 UDP             shared by both heads; transit packets never climb
#                     past routing, so it stays idle
#   6 StaticRouting   one-entry table: destination -> next relay/sink IP
#   5 IP              "final destination or just a hop?" turnstile
#   4 MULTI_DESTINATION controller (the up/down traffic cop, see below)
#   3 MLL_UP/MLL_DOWN one IP->MAC glue per head, each with ARP tables
#   2 CSMA up/down    MACs 2i / 2i+1
#   1 optical PHY up/down
#
# Upward traffic from either head is always forwarded to the shared IP
# stack; downward traffic from IP is forced onto the DOWN branch, so a
# relay can never emit from its receive head.
proc createDualRelay {node_id} {
    global ns channel opt node udp ipr ipif ctr mll mac phy
    global propagation interf_data data_mask position

    set node($node_id) [$ns create-M_Node $opt(tracefile) $opt(cltracefile)]
    set udp($node_id)  [new Module/UW/UDP]
    set ipr($node_id)  [new Module/UW/StaticRouting]
    set ipif($node_id) [new Module/UW/IP]
    set ctr($node_id)  [new Module/UW/MULTI_DESTINATION]
    set mll($node_id,up)   [new Module/UW/MLL]
    set mll($node_id,down) [new Module/UW/MLL]

    $node($node_id) addModule 7 $udp($node_id)  1 "UDP"
    $node($node_id) addModule 6 $ipr($node_id)  1 "IPR"
    $node($node_id) addModule 5 $ipif($node_id) 1 "IPF"
    $node($node_id) addModule 4 $ctr($node_id)  1 "CTR"
    $node($node_id) addModule 3 $mll($node_id,up)   1 "MLL_UP"
    $node($node_id) addModule 3 $mll($node_id,down) 1 "MLL_DOWN"

    # Head creation.  The UP head is the box's ingress: it takes the
    # reception duty and, in ACK mode, answers every DATA with a MAC
    # acknowledgement.  The DOWN head is egress-only and forwards what
    # the IP layer hands down.
    addOpticalHead $node_id up   [expr {2 * $node_id}]
    addOpticalHead $node_id down [expr {2 * $node_id + 1}]

    # Stack plumbing with the controller as the four-way junction below
    # IP: packets from either head climb to IP through it, and packets
    # from IP descend into it, where the branch is selected (always the
    # DOWN branch in this configuration).
    $node($node_id) setConnection $udp($node_id)  $ipr($node_id)  1
    $node($node_id) setConnection $ipr($node_id) $ipif($node_id) 1
    $node($node_id) setConnection $ipif($node_id) $ctr($node_id)  1
    $node($node_id) setConnection $ctr($node_id)  $mll($node_id,up)   1
    $node($node_id) setConnection $ctr($node_id)  $mll($node_id,down) 1
    $node($node_id) setConnection $mll($node_id,up)   $mac($node_id,up)   1
    $node($node_id) setConnection $mll($node_id,down) $mac($node_id,down) 1

    # Manual switch wiring: the controller's downward output is pinned to
    # MLL_DOWN.  Upward traffic always goes to the module above,
    # regardless of this setting; min_delay defaults to 0, so the
    # intra-box hand-off adds no simulated delay of its own.
    $ctr($node_id) setManualLowerlId [$mll($node_id,down) Id_]

    # Same single-octet IP rule as the endpoints; both heads answer for
    # it, but only the UP head is ever targeted as ingress.
    $ipif($node_id) addr [expr {$node_id + 1}]

    # Both heads sit at the SAME position: the box is one physical node
    # and the head-to-head hand-off crosses no water.
    set position($node_id) [new Position/BM]
    $node($node_id) addPosition $position($node_id)
    $position($node_id) setX_ [expr {$node_id * $opt(hop_length)}]
    $position($node_id) setY_ 0.0
    $position($node_id) setZ_ $opt(depth)
}

# Build the line: the source (single "down" head) and the sink (single
# "up" head), with one dual-head relay box for every id in between.
for {set id 0} {$id < $opt(nn)} {incr id} {
    if {$id == $opt(sender_id)} {
        createEndpoint $id down 1
    } elseif {$id == $opt(receiver_id)} {
        createEndpoint $id up [ingressMac $id]
    } else {
        createDualRelay $id
    }
}

# The sink's CBR writes one line per delivered payload (creation and
# reception timestamps) to tracefile_sink.txt; the runner computes the
# per-packet p95 delay from it.
# Remember where this run's trace entries begin; the CBR module appends
# to this file, so a previous run in the same directory must be ignored.
set opt(sink_trace_offset) 0
if {[file exists "tracefile_sink.txt"]} {
    set opt(sink_trace_offset) [file size "tracefile_sink.txt"]
}
$cbr($opt(receiver_id)) setLogSuffix "_sink"

# Sanity banner: shows which PHY/channel/propagation classes the loaded
# libraries actually instantiated, plus the effective link-budget inputs.
set effective_mac_class [$mac(0,down) info class]
set effective_phy_class [$phy(0,down) info class]
set effective_channel_class [$channel info class]
set effective_propagation_class [$propagation(1,up) info class]
# puts "EFFECTIVE optical: topology=dual_head mac_class=$effective_mac_class phy_class=$effective_phy_class channel_class=$effective_channel_class propagation_class=$effective_propagation_class bitrate=$opt(bitrate) effective_phy_launch_power=$opt(phy_launch_power) electrical_tx_power_w=17 acquisition_db=$opt(acq_threshold_db) theta=$opt(theta) water_c=$opt(water_c) relay_boxes=$opt(n_relays) modems=$opt(n_modems)"

# sim_end stops the run only after the pipeline has drained: a packet
# generated just before stoptime crosses each hop after one listen
# window and, in the worst case, max_tx_tries exponential-backoff
# stalls whose mean sum is (2^max_tx_tries - 1) backoff units.  The
# margin covers that per hop plus headroom, so every non-received
# packet is a counted drop, never a silent truncation of the tail.
set opt(backoff_worst_sum) [expr {pow(2.0, $opt(max_tx_tries)) - 1.0}]
set opt(per_hop_drain) [expr {$opt(listen_time) +
    $opt(airtime) * (1.0 + $opt(backoff_worst_sum)) +
    $opt(ack_timeout) + 4.0 * $opt(wait_costant)}]
set opt(sim_end) [expr {$opt(stoptime)
    + ($opt(n_hops) + 2.0) * $opt(per_hop_drain) + 0.5}]
# puts "CSMA timing: technology=optical_dual mac=csma_aloha ack_mode=$opt(ack_mode) relay_boxes=$opt(n_relays) physical_nodes=$opt(nn) modems=$opt(n_modems) water_hops=$opt(n_hops) header_bytes_conceptual=$opt(header_bytes) header_bytes_onair=$opt(header_bytes_onair) packet_bytes=$opt(packet_bytes) airtime_s=$opt(airtime) ack_size_b=$opt(ack_size) ack_airtime_s=$opt(ack_airtime) propagation_s=$opt(propagation_delay) rtt_estimate_s=$opt(rtt_estimate) rtt_mac_estimate_s=$opt(rtt_mac_estimate) listen_time_s=$opt(listen_time) ack_timeout_s=$opt(ack_timeout) wait_costant_s=$opt(wait_costant) backoff_tuner=$opt(backoff_tuner) max_tx_tries=$opt(max_tx_tries) max_backoff_counter=$opt(max_backoff_counter) mean_backoff_stage0_s=[expr {$opt(backoff_tuner) * $opt(rtt_mac_estimate)}] mean_backoff_stage4_s=[expr {$opt(backoff_tuner) * $opt(rtt_mac_estimate) * pow(2.0, $opt(max_backoff_counter))}] buffer_pkts=$opt(buffer_pkts)"

################################
# Configure CBR and addresses  #
################################

# Only the two endpoints run an application.  The sender's CBR targets
# the sink's IP:port; the sink's CBR is configured for the return
# direction but never started, so it never generates traffic.
$cbr($opt(sender_id)) set destAddr_ [$ipif($opt(receiver_id)) addr]
$cbr($opt(sender_id)) set destPort_ $portnum($opt(receiver_id))
$cbr($opt(receiver_id)) set destAddr_ [$ipif($opt(sender_id)) addr]
$cbr($opt(receiver_id)) set destPort_ $portnum($opt(sender_id))

# MLL next-hop resolution (the per-MLL ARP tables).  On the down path an
# MLL turns the next-hop IP carried in the packet into a MAC address, so
# every node's IP is mapped to its INGRESS MAC, the head that receives
# for it.  This is what makes a packet leave relay i's DOWN head and
# land on relay i+1's UP head (or the sink's).  Upstream relay MLLs
# never transmit, but populating them is harmless and keeps the example
# reusable.
for {set src 0} {$src < $opt(nn)} {incr src} {
    set mlls {}
    if {$src == $opt(sender_id) || $src == $opt(receiver_id)} {
        lappend mlls $mll($src)
    } else {
        lappend mlls $mll($src,up) $mll($src,down)
    }
    foreach m $mlls {
        for {set dst 0} {$dst < $opt(nn)} {incr dst} {
            # Every node IP resolves to the ingress head that receives for
            # it.  The node's own entry is harmless and avoids an ARP miss
            # if a local delivery ever targets it.
            $m addentry [$ipif($dst) addr] [ingressMac $dst]
        }
    }
}

################################
# Install the forced IP path   #
################################

# One route per node: "to reach the sink, hand to my right neighbour."
# This tiny table is what lets StaticRouting turn transit packets around
# (step 4 of the header walk): it stamps the new next-hop IP and flips
# the packet downward.  The sink's own entry points at itself and is
# never exercised.  Addresses are validated as single octets (1..255).
set destination [$ipif($opt(receiver_id)) addr]
for {set src 0} {$src < $opt(nn)} {incr src} {
    if {$src < $opt(receiver_id)} {
        set next [expr {$src + 1}]
    } else {
        set next $opt(receiver_id)
    }
    $ipr($src) addRoute $destination [$ipif($next) addr]
}

################################
# Start/stop schedule          #
################################

# The CSMA/ALOHA MAC has no start/stop commands: every modem is active
# from t = 0 to the halt, which is exactly the always-on deployment the
# study's energy accounting bills.  The traffic window is much shorter
# ([starttime, stoptime]); anything still in the pipeline at stoptime
# drains before sim_end.
$ns at $opt(starttime) "$cbr($opt(sender_id)) start"
$ns at $opt(stoptime)  "$cbr($opt(sender_id)) stop"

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

# One compact, human-readable report.  The machine-readable METRICS block
# of ../scenarios/optical_line.tcl is gone: the Python runner keeps using
# that copy, while this one only has to be read by a person.  The MAC
# counters below are the CSMA/ALOHA ones -- the TDMA commands of the
# earlier generations (get_buffer_size, get_sent_pkts, get_recv_pkts) do
# not exist on Module/UW/CSMA_ALOHA.
proc finish {} {
    global ns opt cbr mac

    set sent     [$cbr($opt(sender_id)) getsentpkts]
    set received [$cbr($opt(receiver_id)) getrecvpkts]
    set delay    [$cbr($opt(receiver_id)) getftt]
    set delay_sd [$cbr($opt(receiver_id)) getfttstd]
    # Measure delivered throughput over the actual transfer interval:
    # application start through the final packet's arrival at the sink.
    # getthr() divides by NOW - first_pkt_recvd_time; NOW here is the
    # scheduled finish time, which can be far beyond the last delivery
    # when max_tx_tries is large. Read this run's sink trace instead.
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
        # No sink trace file to read the final arrival time from: fall
        # back to the CBR module's own delivered-throughput counter
        # (delivered payload bytes over NOW - first_pkt_recvd_time),
        # the same quantity the ../scenarios copy reports.
        set thr [$cbr($opt(receiver_id)) getthr]
    }

    # Chain-wide MAC effort, one pass over every head:
    #   queued    residual MAC queues (empty in a healthy drained run)
    #   retries   down-head DATA transmissions beyond the packets the IP
    #             layer handed down, i.e. retransmissions of packets
    #             whose acknowledgement was lost or late
    #   acks      acknowledgements the receiving (up) heads transmitted
    #   backoff_* contention diagnostics of the exponential backoff
    set queued 0
    set retries 0
    set acks 0
    set backoff_sum 0.0
    set backoff_times 0
    for {set id 0} {$id < $opt(nn)} {incr id} {
        set faces {}
        if {$id == $opt(sender_id)} {
            lappend faces down
        } elseif {$id == $opt(receiver_id)} {
            lappend faces up
        } else {
            lappend faces up down
        }
        foreach face $faces {
            set m $mac($id,$face)
            incr queued [$m getQueueSize]
            set backoff_sum [expr {$backoff_sum
                + [$m getMeanBackoffTime] * [$m getTotalBackoffTimes]}]
            set backoff_times [expr {$backoff_times
                + [$m getTotalBackoffTimes]}]
            if {$face eq "down"} {
                set retries [expr {$retries
                    + [$m getDataPktsTx] - [$m getUpLayersDataRx]}]
            } else {
                set acks [expr {$acks + [$m getAckPktsTx]}]
            }
        }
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
    kv "MAC retransmissions"  "$retries"
    kv "MAC acknowledgements" "$acks"
    if {$backoff_times > 0} {
        kv "Backoff events" "$backoff_times"
        kv "Mean backoff"    [fmt_time [expr {$backoff_sum / $backoff_times}]]
    } else {
        kv "Backoff events" "0 (idle channel, no contention)"
    }
    kv "Packets left in queues" "$queued"
    kv "Simulation ended at"    [format "%.4g s" $opt(sim_end)]

    # Per-hop delivery, duplicate-free: hop i's sending head was HANDED
    # `fwd` packets by the IP layer and the next head ACCEPTED `acc`; a
    # gap between the two is real loss.  `tx` additionally counts MAC
    # retransmissions, so `tx > fwd` on a healthy hop only means the
    # ACK machinery retried a colliding packet and succeeded.
    puts ""
    puts "Per-hop delivery"
    set lost 0
    for {set hop 0} {$hop < $opt(n_hops)} {incr hop} {
        set next [expr {$hop + 1}]
        set fwd [$mac($hop,down) getUpLayersDataRx]
        set acc [$mac($next,up) getDataPktsRx]
        set tx  [$mac($hop,down) getDataPktsTx]
        if {$acc < $fwd} {
            incr lost
            puts [format "  hop %d: %d of %d forwarded packets delivered \
(%d MAC transmissions incl. retries)" \
                      [expr {$hop + 1}] $acc $fwd $tx]
        }
    }
    if {$lost == 0} {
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

puts "Starting dual-head multi-hop optical chain (CSMA/ALOHA)"
puts "Path has $opt(n_hops) water hops, $opt(n_relays) dual-head relay boxes"
$ns at [expr {$opt(sim_end) + 1.0}] "finish; $ns halt"
$ns run
