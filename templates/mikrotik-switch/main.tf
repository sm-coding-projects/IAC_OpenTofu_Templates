# main.tf
# -----------------------------------------------------------------------------
# A complete RouterOS "bridge VLAN filtering" setup:
#   1. One bridge (the hardware switch fabric).
#   2. Bridge ports: untagged ACCESS ports (each pinned to one VLAN via PVID)
#      and tagged TRUNK ports (carry every VLAN).
#   3. Per-VLAN membership: which ports are tagged vs untagged in each VLAN.
#   4. (Optional) a tagged VLAN interface on the bridge for management.
#
# CONCEPTS for newcomers:
#   - ACCESS port  = one untagged VLAN. The PVID stamps incoming untagged frames
#                    with that VLAN, and frames for that VLAN leave untagged.
#   - TRUNK port   = many tagged VLANs. Frames keep their 802.1Q tag so the next
#                    device knows which VLAN they belong to.
#   - The BRIDGE itself is an internal port (the switch CPU). To manage the
#     switch over a VLAN, the bridge must be a TAGGED member of that VLAN.
#
# ###########################################################################
# # !!! VLAN-FILTERING LOCKOUT WARNING — READ THIS !!!                       #
# # Turning on vlan_filtering changes how EVERY frame is treated at once.    #
# # If the VLAN you currently manage the switch on is not handled correctly  #
# # (bridge tagged in the mgmt VLAN, and your uplink/PC port in that VLAN),  #
# # you WILL lose access the instant filtering activates and may need        #
# # physical/console recovery.                                               #
# #                                                                          #
# # Safe rollout:                                                            #
# #   1. First apply with enable_vlan_filtering = false. This creates the    #
# #      bridge, ports and VLAN tables WITHOUT enforcing them.               #
# #   2. Verify your management path: the bridge is a TAGGED member of       #
# #      management_vlan_id, and the port you reach the switch through is in #
# #      the right VLAN (access = mgmt PVID, or trunk tagging mgmt).         #
# #   3. THEN set enable_vlan_filtering = true and apply again. Filtering is #
# #      effectively the LAST thing you enable.                             #
# ###########################################################################
# -----------------------------------------------------------------------------

locals {
  # De-duplicated, ordered list of every VLAN id this template manages.
  # distinct() collapses the case where two role VLANs share an id.
  all_vlan_ids = distinct([
    var.management_vlan_id,
    var.data_vlan_id,
    var.voice_or_guest_vlan_id,
  ])

  # For each VLAN id, the set of UNTAGGED member ports = every access port whose
  # PVID equals that VLAN id. (Trunk ports are never untagged here.)
  untagged_by_vlan = {
    for vid in local.all_vlan_ids :
    vid => [for port, port_vid in var.access_ports : port if port_vid == vid]
  }

  # For each VLAN id, the set of TAGGED member ports. Trunk ports carry every
  # VLAN tagged. The bridge interface is added as a tagged member of the
  # MANAGEMENT VLAN only, so the switch CPU stays reachable after filtering.
  tagged_by_vlan = {
    for vid in local.all_vlan_ids :
    vid => concat(
      var.trunk_ports,
      vid == var.management_vlan_id ? [var.bridge_name] : [],
    )
  }
}

# -----------------------------------------------------------------------------
# 1. The bridge.
# vlan_filtering is driven by the variable so you can stage the rollout (apply
# once with it false, verify, then flip it true). See the warning above.
# WHAT YOU CHANGE: bridge_name and enable_vlan_filtering in your tfvars.
# -----------------------------------------------------------------------------
resource "routeros_interface_bridge" "this" {
  name           = var.bridge_name
  vlan_filtering = var.enable_vlan_filtering
  comment        = "Managed by OpenTofu - bridge VLAN filtering"
}

# -----------------------------------------------------------------------------
# 2a. Access ports (untagged). One bridge port per entry in access_ports, each
# pinned to its access VLAN via pvid. Frames arriving untagged get that PVID.
# frame_types + ingress_filtering enforce that a device on an access port can
# only send untagged/priority-tagged frames into its PVID VLAN — this blocks
# VLAN hopping / tag injection from an end device.
# WHAT YOU CHANGE: the access_ports map in your tfvars.
# -----------------------------------------------------------------------------
resource "routeros_interface_bridge_port" "access" {
  for_each = var.access_ports

  bridge            = routeros_interface_bridge.this.name
  interface         = each.key
  pvid              = each.value
  frame_types       = "admit-only-untagged-and-priority-tagged"
  ingress_filtering = true
  comment           = "Access port - untagged VLAN ${each.value}"
}

# -----------------------------------------------------------------------------
# 2b. Trunk / uplink ports (tagged). These carry every VLAN tagged. We leave
# pvid at the device default; ingress_filtering keeps stray VLANs off the trunk,
# and frame_types=admit-only-vlan-tagged rejects any untagged frames arriving on
# the trunk.
# WHAT YOU CHANGE: the trunk_ports list in your tfvars.
# -----------------------------------------------------------------------------
resource "routeros_interface_bridge_port" "trunk" {
  for_each = toset(var.trunk_ports)

  bridge            = routeros_interface_bridge.this.name
  interface         = each.value
  frame_types       = "admit-only-vlan-tagged"
  ingress_filtering = true
  comment           = "Trunk/uplink port - tagged (all VLANs)"
}

# -----------------------------------------------------------------------------
# 3. Per-VLAN membership table. One entry per VLAN id, listing which ports are
# tagged and which are untagged in that VLAN. This is what bridge VLAN filtering
# actually enforces.
# WHAT YOU CHANGE: nothing directly — these are derived from your ports/VLANs.
# -----------------------------------------------------------------------------
resource "routeros_interface_bridge_vlan" "this" {
  for_each = { for vid in local.all_vlan_ids : tostring(vid) => vid }

  bridge   = routeros_interface_bridge.this.name
  vlan_ids = [each.key]

  # Convert numeric VLAN ids/port lists to the Set-of-String the provider wants.
  tagged   = toset([for p in local.tagged_by_vlan[each.value] : tostring(p)])
  untagged = toset(local.untagged_by_vlan[each.value])

  comment = "VLAN ${each.key} membership"

  # Make sure the ports exist before they are referenced by a VLAN.
  depends_on = [
    routeros_interface_bridge_port.access,
    routeros_interface_bridge_port.trunk,
  ]
}

# -----------------------------------------------------------------------------
# 4. (Optional) A tagged VLAN interface on the bridge for management. This gives
# the switch CPU an interface in the management VLAN so you can assign it an IP
# (DHCP client / static address — out of scope for this template) and keep
# managing the box after filtering is on.
# WHAT YOU CHANGE: management_vlan_id in your tfvars (and add an address with
# the routeros_ip_address resource if you want a static mgmt IP).
# -----------------------------------------------------------------------------
resource "routeros_interface_vlan" "management" {
  interface = routeros_interface_bridge.this.name
  name      = "mgmt-vlan${var.management_vlan_id}"
  vlan_id   = var.management_vlan_id
  comment   = "Management VLAN interface on the bridge (tagged)"

  # The bridge must already be a tagged member of the mgmt VLAN.
  depends_on = [routeros_interface_bridge_vlan.this]
}
