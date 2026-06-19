# outputs.tf
# ---------------------------------------------------------------------------
# Handy values printed after "tofu apply" so you can confirm what was created.
# ---------------------------------------------------------------------------

# --- VLANs ------------------------------------------------------------------

output "data_vlan_id" {
  description = "ID of the created data VLAN."
  value       = iosxe_vlan.data.vlan_id
}

output "data_vlan_name" {
  description = "Name of the created data VLAN."
  value       = iosxe_vlan.data.name
}

output "voice_vlan_id" {
  description = "ID of the created voice/guest VLAN."
  value       = iosxe_vlan.voice.vlan_id
}

output "voice_vlan_name" {
  description = "Name of the created voice/guest VLAN."
  value       = iosxe_vlan.voice.name
}

# --- Interfaces -------------------------------------------------------------

output "access_interface_name" {
  description = "Full name of the configured access interface (type + port id)."
  value       = "${iosxe_interface_switchport.access.type}${iosxe_interface_switchport.access.name}"
}

output "access_interface_vlan" {
  description = "VLAN assigned to the access interface."
  value       = iosxe_interface_switchport.access.access_vlan
}

output "trunk_interface_name" {
  description = "Full name of the configured trunk interface (type + port id)."
  value       = "${iosxe_interface_switchport.trunk.type}${iosxe_interface_switchport.trunk.name}"
}

output "trunk_allowed_vlans" {
  description = "VLAN IDs permitted on the trunk interface."
  value       = iosxe_interface_switchport.trunk.trunk_allowed_vlans
}
