# main.tf
# ---------------------------------------------------------------------------
# Creates two VLANs and configures one access port and one trunk port on a
# Cisco switch running IOS-XE with RESTCONF enabled (see README.md).
#
# The iosxe_interface_switchport resource stores the interface FAMILY ("type")
# separately from the numeric port id ("name"). Your access_interface /
# trunk_interface variables are full names like "GigabitEthernet1/0/1", so we
# strip the family prefix below to get the bare id ("1/0/1").
# ---------------------------------------------------------------------------

locals {
  # Remove the interface_type prefix from each full interface name, leaving the
  # numeric port id (e.g. "GigabitEthernet1/0/1" -> "1/0/1").
  access_interface_id = replace(var.access_interface, var.interface_type, "")
  trunk_interface_id  = replace(var.trunk_interface, var.interface_type, "")
}

# --- VLANs ------------------------------------------------------------------

# Data VLAN: regular end-user / workstation traffic.
resource "iosxe_vlan" "data" {
  vlan_id  = var.data_vlan_id
  name     = var.data_vlan_name
  shutdown = false # Keep the VLAN administratively up.
}

# Voice / Guest VLAN: IP phones or isolated guest traffic.
resource "iosxe_vlan" "voice" {
  vlan_id  = var.voice_vlan_id
  name     = var.voice_vlan_name
  shutdown = false
}

# --- Access interface -------------------------------------------------------
# An access port carries a single VLAN to an end device (PC, AP, camera...).
resource "iosxe_interface_switchport" "access" {
  type = var.interface_type        # Interface family, e.g. GigabitEthernet.
  name = local.access_interface_id # Bare port id, e.g. 1/0/1.

  # Pin the port to access mode (single untagged VLAN).
  mode_access = true
  mode_trunk  = false

  # access_vlan is a STRING in this provider, so convert the numeric var.
  access_vlan = tostring(var.access_vlan)

  # Make sure the VLAN exists before assigning a port to it.
  depends_on = [
    iosxe_vlan.data,
    iosxe_vlan.voice,
  ]
}

# --- Trunk interface --------------------------------------------------------
# A trunk port carries multiple tagged VLANs, typically to another switch,
# router, or hypervisor uplink.
resource "iosxe_interface_switchport" "trunk" {
  type = var.interface_type       # Interface family, e.g. GigabitEthernet.
  name = local.trunk_interface_id # Bare port id, e.g. 1/0/24.

  # Pin the port to trunk mode (multiple tagged VLANs).
  mode_trunk  = true
  mode_access = false

  # Comma-separated list of VLAN IDs permitted on the trunk (already a string).
  trunk_allowed_vlans = var.trunk_allowed_vlans

  depends_on = [
    iosxe_vlan.data,
    iosxe_vlan.voice,
  ]
}
