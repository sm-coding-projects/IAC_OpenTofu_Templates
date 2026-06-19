# ---------------------------------------------------------------------------
# outputs.tf
# ---------------------------------------------------------------------------
# Handy values printed after `tofu apply`. Use them to confirm what was
# created/resolved and to reference these objects from other configs.
# ---------------------------------------------------------------------------

# --- Resolved (looked-up) IDs ---

output "device_id" {
  description = "Resolved UUID of the managed FTD device (looked up by name)."
  value       = data.fmc_device.this.id
}

output "security_zone_ids" {
  description = "Resolved UUIDs of the security zones referenced by the access rules."
  value = {
    inside  = data.fmc_security_zone.inside.id
    outside = data.fmc_security_zone.outside.id
    dmz     = data.fmc_security_zone.dmz.id
  }
}

# --- Created object names + IDs ---

output "network_object_ids" {
  description = "IDs of the network objects created by this template."
  value = {
    (fmc_network.inside.name) = fmc_network.inside.id
    (fmc_network.dmz.name)    = fmc_network.dmz.id
  }
}

output "host_object_id" {
  description = "Name and ID of the DMZ server host object."
  value = {
    name = fmc_host.dmz_server.name
    id   = fmc_host.dmz_server.id
  }
}

output "network_group" {
  description = "Name and ID of the internal network group."
  value = {
    name = fmc_network_group.internal.name
    id   = fmc_network_group.internal.id
  }
}

output "port_object" {
  description = "Name and ID of the custom application port object."
  value = {
    name = fmc_port.app.name
    id   = fmc_port.app.id
  }
}

output "port_group" {
  description = "Name and ID of the application port group."
  value = {
    name = fmc_port_group.app.name
    id   = fmc_port_group.app.id
  }
}

# --- Policy + rules ---

output "access_control_policy_id" {
  description = "ID of the access control policy created by this template."
  value       = fmc_access_control_policy.this.id
}

output "access_rule_names" {
  description = "Names of the access rules, in evaluation order (first match wins)."
  value       = [for item in fmc_access_rules.this.items : item.name]
}

output "nat_policy_id" {
  description = "ID of the (optional) FTD NAT policy shell created by this template."
  value       = fmc_ftd_nat_policy.this.id
}

# --- Deployment ---

output "deploy_status" {
  description = "Whether a deploy was triggered (var.enable_deploy) and, if so, the deploy job ID. Remember: changes are inert until deployed AND the policy is assigned to the device in FMC."
  value = var.enable_deploy ? {
    enabled        = true
    deploy_id      = fmc_device_deploy.this[0].id
    device_id_list = fmc_device_deploy.this[0].device_id_list
    } : {
    enabled        = false
    deploy_id      = null
    device_id_list = []
  }
}
