# outputs.tf
# Useful identifiers after a successful apply. None of these are secrets.

output "lan_bridge_name" {
  description = "Name of the LAN bridge interface that was created."
  value       = routeros_interface_bridge.lan.name
}

output "lan_gateway_ip" {
  description = "The router's LAN gateway address (CIDR) assigned to the bridge."
  value       = routeros_ip_address.lan.address
}

output "lan_network" {
  description = "The LAN network/subnet served by DHCP (network base address in CIDR)."
  value       = routeros_ip_dhcp_server_network.lan.address
}

output "dhcp_server_id" {
  description = "Internal RouterOS ID of the DHCP server resource."
  value       = routeros_ip_dhcp_server.lan.id
}

output "dhcp_server_name" {
  description = "Name of the DHCP server bound to the LAN bridge."
  value       = routeros_ip_dhcp_server.lan.name
}

output "dhcp_pool_id" {
  description = "Internal RouterOS ID of the DHCP address pool."
  value       = routeros_ip_pool.lan.id
}

output "nat_rule_id" {
  description = "Internal RouterOS ID of the srcnat masquerade rule."
  value       = routeros_ip_firewall_nat.masquerade.id
}
