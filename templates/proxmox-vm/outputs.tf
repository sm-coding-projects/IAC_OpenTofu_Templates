# =============================================================================
# outputs.tf
# -----------------------------------------------------------------------------
# Handy values printed after `tofu apply`, so you can immediately SSH in or
# wire this VM into other tooling.
# =============================================================================

output "vm_id" {
  description = "Proxmox VM ID assigned to the created VM."
  value       = proxmox_virtual_environment_vm.this.vm_id
}

output "vm_name" {
  description = "Name of the created VM."
  value       = proxmox_virtual_environment_vm.this.name
}

output "ipv4_addresses" {
  description = "All IPv4 addresses reported per network interface by the QEMU guest agent (list of lists). Empty until the agent reports in."
  value       = proxmox_virtual_environment_vm.this.ipv4_addresses
}

output "mac_addresses" {
  description = "MAC addresses of the VM's network interfaces."
  value       = proxmox_virtual_environment_vm.this.mac_addresses
}

output "primary_ipv4" {
  description = "Best-guess primary IPv4 address: the first non-loopback address reported by the guest agent, or null if none yet."
  value = try(
    [
      for addr in flatten(proxmox_virtual_environment_vm.this.ipv4_addresses) :
      addr if addr != "127.0.0.1"
    ][0],
    null
  )
}
