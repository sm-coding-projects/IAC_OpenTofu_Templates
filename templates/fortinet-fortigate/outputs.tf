# ---------------------------------------------------------------------------
# outputs.tf
# ---------------------------------------------------------------------------
# Handy identifiers after `tofu apply`. FortiGate firewall policies are keyed
# by their numeric `policyid`; address objects, services, and VIPs are keyed by
# `name`; static routes by `seq_num`. None of these are secrets, so none are
# marked sensitive. Run `tofu output` to view them.
# ---------------------------------------------------------------------------

output "lan_to_wan_policy_id" {
  description = "Numeric policyid of the LAN->WAN outbound allow policy."
  value       = fortios_firewall_policy.lan_to_wan.policyid
}

output "lan_to_wan_policy_name" {
  description = "Name of the LAN->WAN outbound allow policy."
  value       = fortios_firewall_policy.lan_to_wan.name
}

output "wan_to_dmz_policy_id" {
  description = "Numeric policyid of the WAN->DMZ inbound allow policy."
  value       = fortios_firewall_policy.wan_to_dmz.policyid
}

output "wan_to_dmz_policy_name" {
  description = "Name of the WAN->DMZ inbound allow policy."
  value       = fortios_firewall_policy.wan_to_dmz.name
}

output "lan_subnet_address_name" {
  description = "Name of the LAN subnet address object."
  value       = fortios_firewall_address.lan_subnet.name
}

output "dmz_host_address_name" {
  description = "Name of the DMZ host address object."
  value       = fortios_firewall_address.dmz_host.name
}

output "internal_addrgrp_name" {
  description = "Name of the internal address group."
  value       = fortios_firewall_addrgrp.internal_group.name
}

output "app_service_name" {
  description = "Name of the custom TCP application service."
  value       = fortios_firewallservice_custom.app_service.name
}

output "app_vip_name" {
  description = "Name of the VIP (destination NAT / port forward) object."
  value       = fortios_firewall_vip.app_dnat.name
}

output "static_route_seq_num" {
  description = "Sequence number (identifier) of the example static route."
  value       = fortios_router_static.downstream.seq_num
}
