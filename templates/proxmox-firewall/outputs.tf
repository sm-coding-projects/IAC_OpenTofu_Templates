# ---------------------------------------------------------------------------
# outputs.tf
# ---------------------------------------------------------------------------
# Handy values printed after `tofu apply`. Use them to confirm what was
# created and to reference these objects from other configs.
# ---------------------------------------------------------------------------

output "cluster_firewall_enabled" {
  description = "Whether the cluster-level firewall is enabled."
  value       = proxmox_virtual_environment_cluster_firewall.this.enabled
}

output "security_group_names" {
  description = "Names of the security groups created by this template."
  value = [
    proxmox_virtual_environment_cluster_firewall_security_group.mgmt.name,
    proxmox_virtual_environment_cluster_firewall_security_group.web.name,
  ]
}

output "alias_names" {
  description = "Names of the firewall aliases created by this template."
  value = [
    proxmox_virtual_environment_firewall_alias.lan.name,
    proxmox_virtual_environment_firewall_alias.admin_host.name,
  ]
}

output "ipset_name" {
  description = "Name of the trusted-admins IPSet created by this template."
  value       = proxmox_virtual_environment_firewall_ipset.trusted_admins.name
}

output "protected_vm_id" {
  description = "The VM ID that per-VM firewall options and rules were applied to."
  value       = var.vm_id
}

output "protected_vm_note" {
  description = "Reminder of which node/VM this template is protecting."
  value       = "Firewall enabled on VM ${var.vm_id} on node '${var.node_name}'. SSH (port ${var.ssh_port}) and ping allowed from ${var.admin_source_cidr}."
}
