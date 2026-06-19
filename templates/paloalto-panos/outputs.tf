# ---------------------------------------------------------------------------
# outputs.tf
# ---------------------------------------------------------------------------
# Handy identifiers after `tofu apply`. PAN-OS objects are identified by NAME
# within their location (vsys), so these outputs surface the names you created
# plus the ordered rule names of the security and NAT rulebases. Use them to
# cross-check the firewall config (and remember: nothing is live until you
# COMMIT — see README.md and main.tf).
# ---------------------------------------------------------------------------

output "zone_names" {
  description = "Names of the created security zones (trust, untrust, dmz)."
  value = [
    panos_zone.trust.name,
    panos_zone.untrust.name,
    panos_zone.dmz.name,
  ]
}

output "address_object_names" {
  description = "Names of the created address objects."
  value = [
    panos_address.internal_net.name,
    panos_address.admin_host.name,
    panos_address.dmz_web_host.name,
    panos_address.public_service_ip.name,
  ]
}

output "address_group_name" {
  description = "Name of the static address group."
  value       = panos_address_group.internal_hosts.name
}

output "service_object_names" {
  description = "Names of the created custom service objects."
  value = [
    panos_service.custom_tcp.name,
    panos_service.custom_udp.name,
  ]
}

output "service_group_name" {
  description = "Name of the custom service group."
  value       = panos_service_group.custom_services.name
}

output "administrative_tag_names" {
  description = "Names of the created administrative tags."
  value = [
    panos_administrative_tag.managed.name,
    panos_administrative_tag.egress.name,
  ]
}

output "security_rule_names" {
  description = "Ordered names of the rules in the security rulebase (top-down, first match wins; deny-all is last)."
  value       = [for r in panos_security_policy.rulebase.rules : r.name]
}

output "nat_rule_names" {
  description = "Ordered names of the rules in the NAT rulebase (outbound SNAT, inbound DNAT)."
  value       = [for r in panos_nat_policy.rulebase.rules : r.name]
}

output "vsys" {
  description = "The Virtual System all objects/policies were created in."
  value       = var.vsys
}
