# outputs.tf
#
# Aggregate the per-instance module outputs back into single maps keyed by VM
# name. Because main.tf uses for_each, module.vm is itself a map of instances,
# so we iterate it with for-expressions to collect the values.
#
# The module exposes: vm_id, name, ipv4_addresses, mac_addresses.

output "vms" {
  description = "Map of VM name => { vm_id, name, ipv4_addresses, mac_addresses } for every VM created."
  value = {
    for name, instance in module.vm : name => {
      vm_id          = instance.vm_id
      name           = instance.name
      ipv4_addresses = instance.ipv4_addresses # detected by the QEMU guest agent
      mac_addresses  = instance.mac_addresses
    }
  }
}

output "vm_ids" {
  description = "Map of VM name => assigned Proxmox VM id. Handy for quick reference or piping into other tooling."
  value       = { for name, instance in module.vm : name => instance.vm_id }
}

output "vm_ipv4_addresses" {
  description = "Map of VM name => list of detected IPv4 addresses (reported by the guest agent). Empty until the agent is running and has leased/assigned an address."
  value       = { for name, instance in module.vm : name => instance.ipv4_addresses }
}

output "vm_mac_addresses" {
  description = "Map of VM name => list of NIC MAC addresses. Useful for DHCP reservations or firewall rules."
  value       = { for name, instance in module.vm : name => instance.mac_addresses }
}
