# =============================================================================
# proxmox-vm module - outputs.tf
# Useful identifiers and addresses the caller can wire into other resources or
# print for the operator.
# =============================================================================

output "vm_id" {
  description = "The VM id assigned by Proxmox (explicit vm_id, or the auto-assigned one)."
  value       = proxmox_virtual_environment_vm.this.vm_id
}

output "name" {
  description = "The VM display name."
  value       = proxmox_virtual_environment_vm.this.name
}

output "ipv4_addresses" {
  description = "IPv4 addresses detected via the QEMU guest agent (list of lists, one per network interface). Empty until the agent reports and only populated when agent_enabled = true."
  value       = proxmox_virtual_environment_vm.this.ipv4_addresses
}

output "mac_addresses" {
  description = "MAC addresses of the VM network interfaces."
  value       = proxmox_virtual_environment_vm.this.mac_addresses
}
