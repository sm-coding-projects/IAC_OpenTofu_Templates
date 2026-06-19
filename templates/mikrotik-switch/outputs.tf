# outputs.tf
# -----------------------------------------------------------------------------
# Handy values after `tofu apply`: the bridge name, the VLAN ids in play, the
# port->VLAN access mapping, and the management VLAN interface name.
# -----------------------------------------------------------------------------

output "bridge_name" {
  description = "Name of the managed bridge interface."
  value       = routeros_interface_bridge.this.name
}

output "vlan_filtering_enabled" {
  description = "Whether 802.1Q VLAN filtering is currently enforced on the bridge."
  value       = routeros_interface_bridge.this.vlan_filtering
}

output "configured_vlan_ids" {
  description = "All VLAN ids configured on the bridge (management, data, voice/guest)."
  value       = local.all_vlan_ids
}

output "access_port_vlan_map" {
  description = "Map of access interface name => untagged (PVID) VLAN id."
  value       = var.access_ports
}

output "trunk_ports" {
  description = "Interfaces configured as tagged trunk/uplink ports."
  value       = var.trunk_ports
}

output "vlan_tagged_members" {
  description = "Per-VLAN list of tagged member ports (includes the bridge itself on the management VLAN)."
  value       = local.tagged_by_vlan
}

output "vlan_untagged_members" {
  description = "Per-VLAN list of untagged (access) member ports."
  value       = local.untagged_by_vlan
}

output "management_vlan_interface" {
  description = "Name of the tagged management VLAN interface created on the bridge."
  value       = routeros_interface_vlan.management.name
}
