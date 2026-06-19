# ---------------------------------------------------------------------------
# outputs.tf
# ---------------------------------------------------------------------------
# Handy identifiers after `tofu apply`. The alias resources expose their name;
# the firewall_filter and unbound_host_override resources expose a UUID `id`
# you can use to find the object in the OPNsense GUI/API.
# ---------------------------------------------------------------------------

output "admin_source_alias_name" {
  description = "Name of the created trusted-admin alias."
  value       = opnsense_firewall_alias.admin_source.name
}

output "admin_source_alias_id" {
  description = "UUID of the trusted-admin alias in OPNsense."
  value       = opnsense_firewall_alias.admin_source.id
}

output "admin_ports_alias_name" {
  description = "Name of the created admin management-ports alias."
  value       = opnsense_firewall_alias.admin_ports.name
}

output "web_ports_alias_name" {
  description = "Name of the created outbound web-ports alias."
  value       = opnsense_firewall_alias.web_ports.name
}

output "admin_to_firewall_rule_id" {
  description = "UUID of the pass rule allowing admin access to the firewall management ports."
  value       = opnsense_firewall_filter.admin_to_firewall.id
}

output "lan_web_out_rule_id" {
  description = "UUID of the pass rule allowing LAN clients outbound web access."
  value       = opnsense_firewall_filter.lan_web_out.id
}

output "lan_default_deny_rule_id" {
  description = "UUID of the terminal default-deny block rule on the LAN interface."
  value       = opnsense_firewall_filter.lan_default_deny.id
}

output "firewall_dns_record_id" {
  description = "UUID of the optional Unbound DNS host override for the firewall."
  value       = opnsense_unbound_host_override.firewall_record.id
}
