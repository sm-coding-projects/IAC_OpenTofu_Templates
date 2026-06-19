# outputs.tf
# -----------------------------------------------------------------------------
# Handy values printed after `tofu apply`. Useful for connecting to the
# container or for wiring this template into other modules.
# -----------------------------------------------------------------------------

output "id" {
  description = "Proxmox internal resource ID for the container (format: <node>/<vm_id>)."
  value       = proxmox_virtual_environment_container.this.id
}

output "vm_id" {
  description = "Numeric container ID (CTID) assigned by Proxmox."
  value       = proxmox_virtual_environment_container.this.vm_id
}

output "node_name" {
  description = "Proxmox node hosting the container."
  value       = proxmox_virtual_environment_container.this.node_name
}

output "hostname" {
  description = "Hostname configured for the container."
  value       = var.hostname
}

# Note: unlike VMs, the bpg/proxmox container resource does not always report a
# discovered IP list. We surface the IPv4 address you CONFIGURED here. When set
# to "dhcp", check the Proxmox UI or the container console for the leased IP.
output "ipv4_address" {
  description = "The IPv4 address configured on the container's NIC ('dhcp' or a static CIDR)."
  value       = var.ipv4_address
}
