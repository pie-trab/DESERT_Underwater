#
# N-hop underwater optical chain with dual-modem relay boxes.
#
#   source -> [ relay 1 ] -> ... -> [ relay N-1 ] -> sink
#
# Each relay is ONE DESERT M_Node with two optical heads: an upstream-facing
# receiver and a downstream-facing transmitter.  The two heads share one IP
# address and one static route, so the relay performs ordinary store-and-
# forward IP forwarding.  A chain with N water hops uses exactly 2N optical
# modems: one at the source, two per intermediate relay, one at the sink.
#
# HOW A PACKET CROSSES ONE RELAY (receiving head -> transmitting head)
# -------------------------------------------------------------------
# The two heads of a relay box are colocated: there is no optical link
# and no water gap between them.  A packet handed from the upstream
# (receive) head to the downstream (transmit) head travels only through
# the node's internal module stack, in seven steps:
#
#   1. WATER IN: the previous node transmits in its own TDMA slot.  The
#      one shared optical channel offers the packet to every PHY; each
#      PHY computes its own received power through its private
#      propagation object (finite-aperture Beer-Lambert with fixed c)
#      and its threshold model decides whether it arrives corrupted.
#   2. MAC FILTER: every TDMA MAC compares the packet's MAC destination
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
#   7. WATER OUT: the DOWN head's TDMA MAC queues the packet and
#      transmits it in its own slot, at most one packet per slot
#      (the down head's "tx" counter).
#
# Steps 2-6 cost no airtime and consume no TDMA slot: the intra-box
# hand-off is in-memory stack traffic with zero simulated delay.  The
# only real scheduling cost is step 7, the wait for the DOWN head's slot.
# Slots run in chain order (source = slot 0, relay i = slot i, sink =
# last), so a packet arriving during slot i is typically retransmitted
# in slot i+1 of the same frame: a busy pipeline advances about one
# slot per hop and crosses the chain in roughly one frame duration.
#
# The two heads of a relay are never active at the same time.  TDMA gives
# the source and the N-1 downstream relay heads one transmission slot each;
# upstream heads and the sink use a dummy slot.  This is conservative but
# avoids the distance-zero self-interference that the plain optical model
# would see if both colocated heads were active together.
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
# Human-readable manual copy of ../scenarios/optical_line.tcl: the
# simulation is identical, but the console output is a plain summary
# instead of the machine-readable EFFECTIVE/METRICS dump.
#
# Run it with named parameters (unknown keys are rejected):
#   ns optical_line.tcl n_relays=3 hop_length=50 water_c=0.32 stoptime=60
#
# The positional form used by the Python runner is still accepted:
#   ns optical_line.tcl \
#       n_relays cbr_period packet_size hop_length depth stop_time \
#       rngstream poisson_traffic water_c effective_phy_launch_power [guard_time]
#
# ../manual/run_simulation.sh launches sweeps of this copy with named
# parameters.
#
# n_relays = N - 1.  hop_length is the WATER hop between neighbouring
# physical nodes; the two heads inside one relay box sit at the same
# position, so the intra-box distance is zero.  D = (n_relays + 1) *
# hop_length.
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

# TDMA parameters.  The frame is a repeating grid of transmission slots;
# every modem owns one slot (layout described near the derived counts
# below) and may transmit only inside it.  One packet per slot per frame
# is what caps the chain's pipeline capacity.
set opt(frame_duration)     0.1           ;# s: placeholder; the real frame is derived below
set opt(auto_frame_duration) 1             ;# documentation only; the frame is set explicitly below
set opt(guard_time)         0.001         ;# s: per-slot guard for late energy and processing
set opt(max_packet_per_slot) 1            ;# pipeline capacity: packets per modem per frame
set opt(queue_size)         4096          ;# packets a modem buffers while waiting for its slot
set opt(drop_old_)          0             ;# 0: drop the NEW packet when full (the overload loss mode)

# Diagnostics and traces.  Module-level .tr/.cltr output is off by
# default; the per-packet sink delay trace is a separate CBR-level file
# enabled further below.
set opt(debug)              0
set opt(trace_files)        0
set opt(trace_prefix)       "multi_hop_optical_dual"
set opt(maxinterval)        1.0           ;# s: MIV interference memory at each PHY

################################
# Optional command-line values  #
################################

# Two accepted forms:
#   1. The legacy positional list used by the Python runner (core.py):
#        n_relays cbr_period packet_size hop_length depth stop_time
#        rngstream poisson_traffic water_c effective_phy_launch_power
#        [guard_time]
#   2. Any number of key=value pairs, as sent by ../run_sim.sh.  Every key
#      must be one of the opt() names defined above; keys that are not
#      given keep their default value from that block.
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
    if {$argc != 10 && $argc != 11} {
        puts "Usage: ns optical_line.tcl n_relays cbr_period packet_size hop_length depth stop_time rngstream poisson_traffic water_c effective_phy_launch_power \[guard_time\]"
        exit 1
    }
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
    if {$argc == 11} {
        set opt(guard_time)   [lindex $argv 10]
    }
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

# Derived topology counts.
#   nn         physical M_Nodes on the line: source + n_relays boxes + sink.
#   n_modems   optical heads: 1 at the source + 2 per box + 1 at the sink.
#   n_hops     water hops = nn - 1 = N.
#   n_tx_slots TDMA slots per frame = n_relays + 2, laid out as
#                slot 0            source (relay UP heads share it as a
#                                  dummy: they never transmit, so it is safe)
#                slot 1..n_relays  relay i's DOWN head transmits in slot i
#                slot n_relays+1   sink (dummy: never transmits)
#   Node IPs are "node_id + 1" and are carried as a single octet by
#   UWIP/StaticRouting (values validated in 1..255), which bounds any
#   chain this scenario can express at N = 254 water hops.
set opt(nn)            [expr {$opt(n_relays) + 2}]
set opt(n_modems)      [expr {2 * $opt(n_relays) + 2}]
set opt(sender_id)     0
set opt(receiver_id)   [expr {$opt(nn) - 1}]
set opt(n_hops)        [expr {$opt(nn) - 1}]
set opt(n_tx_slots)    [expr {$opt(n_relays) + 2}]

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
# routing, the MLL IP-to-MAC glue, UDP/CBR applications, the TDMA MAC,
# the emulated optical channel/propagation/PHY, and the MULTI_DESTINATION
# controller used by the dual-head relays.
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
load libuwtdma.so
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
# RNG stream, so different seeds never reuse the same Poisson arrivals.
set ns [new Simulator]
$ns use-Miracle

global defaultRNG
for {set k 0} {$k < $opt(rngstream)} {incr k} {
    $defaultRNG next-substream
}

################################
# Trace files                  #
################################

# Off by default (/dev/null): the run stays lean and the summary is
# printed at the end; the sink's per-packet CBR trace is separate and
# always written (tracefile_enabler_ / setLogSuffix below).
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

# Class-level defaults set before any instance exists; every CBR, TDMA
# MAC and optical PHY created below inherits them.
Module/UW/CBR set packetSize_         $opt(pktsize)
Module/UW/CBR set period_             $opt(cbr_period)
Module/UW/CBR set PoissonTraffic_     $opt(poisson_traffic)
Module/UW/CBR set tracefile_enabler_  1
Module/UW/CBR set debug_              $opt(debug)

# tot_slots counts the source + the n downstream relay heads + the
# sink's dummy slot = n + 2 slots per frame (layout above).  fair_mode
# derives each modem's slot position from its slot number.
Module/UW/TDMA set frame_duration      $opt(frame_duration)
Module/UW/TDMA set guard_time          $opt(guard_time)
Module/UW/TDMA set tot_slots           $opt(n_tx_slots)
Module/UW/TDMA set fair_mode           1
Module/UW/TDMA set max_packet_per_slot $opt(max_packet_per_slot)
Module/UW/TDMA set queue_size_         $opt(queue_size)
Module/UW/TDMA set drop_old_           $opt(drop_old_)
Module/UW/TDMA set sea_trial_          0
Module/UW/TDMA set mac2phy_delay_      [expr {1.0e-9}]
Module/UW/TDMA set debug_              $opt(debug)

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
# transmission.  Two facts keep that harmless: TDMA never lets two modems
# transmit at once, and the MAC destination filter drops packets heard
# by non-destined modems.  All PHYs share one rectangular spectral mask
# (395 nm, 10 MHz), so any time overlap would be full-band interference.
set channel [new Module/UW/Optical/Channel]
set data_mask [new MSpectralMask/Rect]
$data_mask setFreq      $opt(freq)
$data_mask setBandwidth $opt(bw)

################################
# Node-construction procedures #
################################

# Create one optical modem head (layer 2 MAC + layer 1 PHY) below an
# already-created MLL.  A head is a full, independently addressed modem:
# its own TDMA MAC (address + slot), its own optical PHY, its own
# receiving-side propagation object and its own interference memory.
# A relay box is two of these glued to one shared IP stack; an endpoint
# has a single head.
proc addOpticalHead {node_id face mac_addr slot_id} {
    global ns channel opt node mac phy propagation interf_data data_mask

    set mac($node_id,$face) [new Module/UW/TDMA]
    set phy($node_id,$face) [new Module/UW/OPTICAL/PHY]
    $node($node_id) addModule 2 $mac($node_id,$face) 1 "MAC"
    $node($node_id) addModule 1 $phy($node_id,$face) 1 "PHY"
    $node($node_id) setConnection $mac($node_id,$face) $phy($node_id,$face) 1
    $node($node_id) addToChannel $channel $phy($node_id,$face) 1

    # Propagation object dedicated to this head.  DESERT computes
    # received power at the receiver, so every head owns a copy of the
    # same analytic fixed-c water model.  The two heads of a relay are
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
    # concurrent signals at this PHY to evaluate SINR.  With TDMA keeping
    # transmissions disjoint in time, it stays quiet in healthy runs.
    set interf_data($node_id,$face) [new MInterference/MIV]
    $interf_data($node_id,$face) set maxinterval_ $opt(maxinterval)
    $interf_data($node_id,$face) set debug_ $opt(debug)
    $phy($node_id,$face) setInterference $interf_data($node_id,$face)
    $phy($node_id,$face) setSpectralMask $data_mask

    # Identity and schedule: the MAC address is what upstream neighbours
    # target (the ingress MAC); the slot is when this head may transmit.
    $mac($node_id,$face) setMacAddr $mac_addr
    $mac($node_id,$face) setSlotNumber $slot_id
}

# Standard single-head endpoint.  Stack layers, top to bottom (data only
# flows between adjacent layers): 8 CBR, 7 UDP, 6 StaticRouting, 5 IP,
# 3 MLL, 2 MAC, 1 PHY.  "face" names the single head: "down"
# (transmitting) at the source, "up" (receiving) at the sink.  Only
# endpoints run applications; the sink's CBR exists so its UDP has a
# port to receive on, and is never started.
proc createEndpoint {node_id face mac_addr slot_id} {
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
    addOpticalHead $node_id $face $mac_addr $slot_id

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
# optical modem heads.  This is the store-and-forward heart of the chain
# (the numbered walk is in the file header); the stack from the top:
#
#   7 UDP             shared by both heads; transit packets never climb
#                     past routing, so it stays idle
#   6 StaticRouting   one-entry table: destination -> next relay/sink IP
#   5 IP              "final destination or just a hop?" turnstile
#   4 MULTI_DESTINATION controller (the up/down traffic cop, see below)
#   3 MLL_UP/MLL_DOWN one IP->MAC glue per head, each with ARP tables
#   2 TDMA up/down    MACs 2i / 2i+1, slots 0 (dummy) / i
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

    # Head creation and scheduling.  The UP head is ingress-only: it
    # takes the box's reception duty and, like the source, sits on slot 0
    # as a dummy (it never transmits, so sharing slot 0 is safe).  The
    # DOWN head is egress-only and owns this box's real transmission
    # slot, numbered by its chain position (slot i), so a packet
    # received during slot i-1 can leave one slot later in the same
    # frame.
    addOpticalHead $node_id up   [expr {2 * $node_id}]     0
    addOpticalHead $node_id down [expr {2 * $node_id + 1}] $node_id

    # Stack plumbing with the controller as the four-way junction below
    # IP: packets from either head climb to IP through it, and packets
    # from IP descend into it, where the branch is selected (always the
    # DOWN branch in this configuration).
    $node($node_id) setConnection $udp($node_id)  $ipr($node_id)  1
    $node($node_id) setConnection $ipr($node_id)  $ipif($node_id) 1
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

# Build the line: the source (single "down" head, slot 0), the sink
# (single "up" head, last slot as a dummy), and one dual-head relay box
# for every id in between.
for {set id 0} {$id < $opt(nn)} {incr id} {
    if {$id == $opt(sender_id)} {
        createEndpoint $id down 1 0
    } elseif {$id == $opt(receiver_id)} {
        createEndpoint $id up [ingressMac $id] [expr {$opt(nn) - 1}]
    } else {
        createDualRelay $id
    }
}

# The sink's CBR writes one line per delivered payload (creation and
# reception timestamps) to tracefile_sink.txt, should you want the full
# delay distribution; the summary below uses the CBR mean and std only.
$cbr($opt(receiver_id)) setLogSuffix "_sink"

# Derive the real TDMA schedule from the complete simulated protocol
# packet and the worst-case one-hop propagation time:
#   airtime = payload + CBR/UDP/IP headers at the 10 Mbit/s PHY rate
#   prop.   = one water hop at c/n_water = 2.25e8 m/s (the intra-box
#             head-to-head distance is zero, so the water hop is
#             exactly hop_length)
#   slot    = airtime + propagation + guard
#   frame   = n_tx_slots * slot, the chain-wide cycle time
# Each transmitting modem gets one full slot per frame, whatever the
# load; max_packet_per_slot above is what bounds the per-frame usage.
set opt(cbr_header_bytes) [$cbr(0) getcbrheadersize]
set opt(udp_header_bytes) [$udp(0) getudpheadersize]
set opt(ip_header_bytes)  [$ipif(0) getipheadersize]
set opt(header_bytes) [expr {$opt(cbr_header_bytes) +
    $opt(udp_header_bytes) + $opt(ip_header_bytes)}]
set opt(packet_bytes) [expr {$opt(pktsize) + $opt(header_bytes)}]
set opt(airtime) [expr {8.0 * $opt(packet_bytes) / $opt(bitrate)}]
set opt(packet_time) $opt(airtime)
set opt(propagation_speed) 225000000.0
set opt(propagation_delay) [expr {$opt(hop_length) /
    $opt(propagation_speed)}]
set opt(slot_duration) [expr {$opt(airtime) + $opt(propagation_delay) +
    $opt(guard_time)}]
set opt(frame_duration) [expr {$opt(n_tx_slots) * $opt(slot_duration)}]
# Push the derived frame into every MAC; the class default above was only
# a placeholder.  fair_mode derives each modem's slot position inside the
# frame from its slot number.
for {set id 0} {$id < $opt(nn)} {incr id} {
    if {$id == $opt(sender_id) || $id == $opt(receiver_id)} {
        set face [expr {$id == $opt(sender_id) ? "down" : "up"}]
        $mac($id,$face) set frame_duration $opt(frame_duration)
    } else {
        $mac($id,up)   set frame_duration $opt(frame_duration)
        $mac($id,down) set frame_duration $opt(frame_duration)
    }
}
# sim_end stops the MACs only after the pipeline has drained: a packet
# generated just before stoptime can wait up to one frame per hop for
# its relay's slot, so (n_hops + 2) frames of margin cover the worst case
# (source slot + one slot per hop + headroom); +0.5 s tops off the last
# reception events.
set opt(sim_end) [expr {$opt(stoptime)
    + ($opt(n_hops) + 2) * $opt(frame_duration) + 0.5}]
# Everything the run needs is known now: print a readable summary once.
# It replaces the machine-readable EFFECTIVE/TDMA lines of the runner copy.
puts ""
puts "==================== OPTICAL CHAIN ===================="
puts "Configuration"
kv "Water hops"             "$opt(n_hops)"
kv "Relay boxes"            "$opt(n_relays)"
kv "Optical modems"         "$opt(n_modems)"
kv "TDMA slots per frame"   "$opt(n_tx_slots)"
kv "Distance"               [format "%.6g m" [expr {$opt(n_hops) * $opt(hop_length)}]]
kv "Hop length"             [format "%.6g m" $opt(hop_length)]
kv "Water extinction c"     [format "%g 1/m" $opt(water_c)]
kv "PHY bit rate"           [fmt_rate $opt(bitrate)]
kv "Effective launch power" [format "%g W" $opt(phy_launch_power)]
puts ""
puts "Traffic"
kv "Payload"                "$opt(pktsize) B"
kv "On-air packet"          "$opt(packet_bytes) B (payload + headers)"
kv "Mean packet interval"   [fmt_time $opt(cbr_period)]
kv "Offered payload rate"   [fmt_rate [expr {$opt(pktsize) * 8.0 / $opt(cbr_period)}]]
kv "Traffic window"         [format "%.4g to %.4g s" $opt(starttime) $opt(stoptime)]
puts ""
puts "Frame timing"
kv "Airtime per packet"     [fmt_time $opt(airtime)]
kv "One-hop propagation"    [fmt_time $opt(propagation_delay)]
kv "Guard time"             [fmt_time $opt(guard_time)]
kv "Slot duration"          [fmt_time $opt(slot_duration)]
kv "Frame duration"         [fmt_time $opt(frame_duration)]
puts "======================================================"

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

# Every MAC runs from t = 0 to sim_end: the modems are ALWAYS ON for the
# whole run, which is the deployment the study's energy accounting bills.
# The traffic window is much shorter ([starttime, stoptime]); anything
# still in the pipeline at stoptime drains before sim_end.
for {set id 0} {$id < $opt(nn)} {incr id} {
    if {$id == $opt(sender_id) || $id == $opt(receiver_id)} {
        set face [expr {$id == $opt(sender_id) ? "down" : "up"}]
        $ns at 0.0 "$mac($id,$face) start"
        $ns at $opt(sim_end) "$mac($id,$face) stop"
    } else {
        $ns at 0.0 "$mac($id,up) start"
        $ns at 0.0 "$mac($id,down) start"
        $ns at $opt(sim_end) "$mac($id,up) stop"
        $ns at $opt(sim_end) "$mac($id,down) stop"
    }
}
$ns at $opt(starttime) "$cbr($opt(sender_id)) start"
$ns at $opt(stoptime)  "$cbr($opt(sender_id)) stop"

################################
# End-of-run summary           #
################################

# One compact, human-readable report.  The machine-readable METRICS block
# of ../scenarios/optical_line.tcl is gone: the Python runner keeps using
# that copy, while this one only has to be read by a person.
proc finish {} {
    global ns opt cbr mac

    set sent     [$cbr($opt(sender_id)) getsentpkts]
    set received [$cbr($opt(receiver_id)) getrecvpkts]
    set delay    [$cbr($opt(receiver_id)) getftt]
    set delay_sd [$cbr($opt(receiver_id)) getfttstd]
    set thr      [$cbr($opt(receiver_id)) getthr]

    # Residual MAC queues: in a healthy run the drain margin empties them.
    set queued 0
    for {set id 0} {$id < $opt(nn)} {incr id} {
        if {$id == $opt(sender_id)} {
            incr queued [$mac($id,down) get_buffer_size]
        } elseif {$id == $opt(receiver_id)} {
            incr queued [$mac($id,up) get_buffer_size]
        } else {
            incr queued [$mac($id,up) get_buffer_size]
            incr queued [$mac($id,down) get_buffer_size]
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
        kv "Delivered throughput"     [fmt_rate $thr]
    } else {
        kv "Mean end-to-end delay"    "n/a (nothing delivered)"
        kv "Delay standard deviation" "n/a"
        kv "Delivered throughput"     "0 bit/s"
    }
    kv "Packets left in queues" "$queued"
    kv "Simulation ended at"    [format "%.4g s" $opt(sim_end)]

    # Per-hop delivery: transmissions of hop i's sending head against
    # receptions at hop i+1's receiving head.  Only failures are listed.
    puts ""
    puts "Per-hop delivery"
    set lost 0
    for {set hop 0} {$hop < $opt(n_hops)} {incr hop} {
        set tx [$mac($hop,down) get_sent_pkts]
        set next [expr {$hop + 1}]
        set rx [$mac($next,up) get_recv_pkts]
        if {$rx < $tx} {
            incr lost
            puts [format "  hop %d: %d of %d packets delivered" \
                      [expr {$hop + 1}] $rx $tx]
        }
    }
    if {$lost == 0} {
        puts "  every hop delivered all transmitted packets"
    }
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
