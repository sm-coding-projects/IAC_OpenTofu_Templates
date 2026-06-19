# ===========================================================================
# main.tf  --  Proxmox-native firewall (cluster-level + per-VM example)
# ===========================================================================
#
#  !!!!!!!!!!!!!!!!!!!!!!  LOCKOUT WARNING -- READ THIS  !!!!!!!!!!!!!!!!!!!!!
#
#  This template sets the CLUSTER default INPUT policy to DROP (see
#  default_input_policy). With DROP, anything NOT explicitly allowed is
#  blocked -- INCLUDING the Proxmox web UI (8006) and SSH to your NODE if you
#  do not have matching allow-rules at the datacenter/node level.
#
#  Before you run `tofu apply`:
#    1. Set admin_source_cidr to the EXACT source you manage Proxmox from
#       (e.g. your workstation's public/LAN IP as a /32). This template
#       creates an allow-rule for SSH + ICMP from that source on the VM.
#    2. Make sure you ALSO have a way into the Proxmox NODE itself (a
#       datacenter/node allow-rule for 8006/22 from your admin IP, or
#       physical/console access). This template manages the CLUSTER policy
#       and the VM rules; it does NOT create node-level management rules.
#    3. Keep a console session (Proxmox shell / IPMI / KVM) open while you
#       apply, so you can roll back if you lock yourself out.
#
#  If unsure, set default_input_policy = "ACCEPT" first, confirm your
#  allow-rules work, THEN switch to "DROP".
#
#  !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
# ===========================================================================


# ---------------------------------------------------------------------------
# 1. Cluster (datacenter) firewall
# ---------------------------------------------------------------------------
# Master switch + default policies for the whole cluster. Per-VM rules below
# only have an effect once the firewall is enabled here.
#
# CHANGE: usually nothing -- driven by variables. The default INPUT policy is
# DROP (deny-by-default). See the lockout warning above.
# ---------------------------------------------------------------------------
resource "proxmox_virtual_environment_cluster_firewall" "this" {
  enabled = var.enable_cluster_firewall

  # Default policies for traffic to/from guests at the cluster level.
  input_policy  = var.default_input_policy  # DROP = secure default
  output_policy = var.default_output_policy # ACCEPT = guests can talk out

  # Leave ebtables on (layer-2 filtering) -- the Proxmox default.
  ebtables = true

  # Rate-limit firewall logging so a flood cannot fill your logs.
  log_ratelimit {
    enabled = true
    burst   = 5
    rate    = "1/second"
  }
}


# ---------------------------------------------------------------------------
# 2. Named aliases  (human-friendly names for CIDRs)
# ---------------------------------------------------------------------------
# Aliases let you reference "lan" or "admin_host" in rules instead of raw
# CIDRs. Defined at the cluster level (no node_name/vm_id) so they are
# reusable everywhere.
#
# CHANGE: the CIDR values via var.lan_cidr and var.admin_source_cidr.
# ---------------------------------------------------------------------------

# Your trusted LAN range.
resource "proxmox_virtual_environment_firewall_alias" "lan" {
  name    = "lan"
  cidr    = var.lan_cidr
  comment = "Trusted LAN range (managed by OpenTofu)"
}

# Your trusted management/admin source (workstation or jump host).
resource "proxmox_virtual_environment_firewall_alias" "admin_host" {
  name    = "admin_host"
  cidr    = var.admin_source_cidr
  comment = "Trusted admin/management source (managed by OpenTofu)"
}


# ---------------------------------------------------------------------------
# 3. IPSet  (a named set of CIDRs you can match in rules)
# ---------------------------------------------------------------------------
# Example: a "trusted_admins" ipset that currently contains your LAN and
# admin host. Add more cidr{} blocks as your trusted sources grow.
#
# CHANGE: add/remove cidr{} entries as needed.
# ---------------------------------------------------------------------------
resource "proxmox_virtual_environment_firewall_ipset" "trusted_admins" {
  name    = "trusted_admins"
  comment = "Trusted management sources (managed by OpenTofu)"

  cidr {
    name    = var.lan_cidr
    comment = "Trusted LAN"
  }

  cidr {
    name    = var.admin_source_cidr
    comment = "Admin host"
  }
}


# ---------------------------------------------------------------------------
# 4. Reusable security groups
# ---------------------------------------------------------------------------
# Security groups bundle rules so you can attach them to many VMs/CTs by name.
# These live at the cluster level. We attach them to the VM in section 6.
# ---------------------------------------------------------------------------

# "mgmt": allow SSH and ICMP ping ONLY from your trusted admin source.
# This is the rule set that keeps you from being locked out of the VM.
resource "proxmox_virtual_environment_cluster_firewall_security_group" "mgmt" {
  name    = "mgmt"
  comment = "Management access: SSH + ping from admin host (managed by OpenTofu)"

  # Allow SSH from the admin host alias.
  rule {
    type    = "in"
    action  = "ACCEPT"
    source  = "+${proxmox_virtual_environment_firewall_alias.admin_host.name}"
    proto   = "tcp"
    dport   = tostring(var.ssh_port)
    log     = "info"
    comment = "Allow SSH from admin host"
    enabled = true
  }

  # Allow ICMP echo (ping) from the admin host alias for reachability checks.
  rule {
    type    = "in"
    action  = "ACCEPT"
    source  = "+${proxmox_virtual_environment_firewall_alias.admin_host.name}"
    proto   = "icmp"
    log     = "nolog"
    comment = "Allow ping from admin host"
    enabled = true
  }
}

# "web": allow HTTP (80) and HTTPS (443) from anywhere. Attach this only to
# VMs that should be publicly reachable web servers.
resource "proxmox_virtual_environment_cluster_firewall_security_group" "web" {
  name    = "web"
  comment = "Public web access: HTTP + HTTPS (managed by OpenTofu)"

  rule {
    type    = "in"
    action  = "ACCEPT"
    proto   = "tcp"
    dport   = "80"
    log     = "nolog"
    comment = "Allow HTTP"
    enabled = true
  }

  rule {
    type    = "in"
    action  = "ACCEPT"
    proto   = "tcp"
    dport   = "443"
    log     = "nolog"
    comment = "Allow HTTPS"
    enabled = true
  }
}


# ---------------------------------------------------------------------------
# 5. Enable the firewall ON the protected VM
# ---------------------------------------------------------------------------
# The per-VM firewall must be turned on for VM rules to take effect.
# input_policy here is the VM's default for inbound traffic; we keep DROP so
# only the rules we attach below are allowed.
#
# CHANGE: node_name and vm_id via variables.
# ---------------------------------------------------------------------------
resource "proxmox_virtual_environment_firewall_options" "vm" {
  node_name = var.node_name
  vm_id     = var.vm_id

  # Turn the VM-level firewall ON.
  enabled = true

  # Per-VM default policies. DROP inbound = only explicitly-allowed traffic
  # (the rules in section 6) gets through.
  input_policy  = "DROP"
  output_policy = "ACCEPT"

  # Log dropped inbound packets at "info" so you can debug what is blocked.
  log_level_in  = "info"
  log_level_out = "nolog"

  # Leave these at safe defaults for typical Linux guests.
  dhcp      = false
  macfilter = true
  ndp       = true
}


# ---------------------------------------------------------------------------
# 6. Attach rules to the protected VM
# ---------------------------------------------------------------------------
# We reference the "mgmt" security group (SSH + ping from admin host) so the
# VM stays reachable, plus an explicit rule allowing established traffic from
# the LAN alias. Everything else is denied by the VM's DROP input policy.
#
# CHANGE: add/remove rule{} blocks or reference the "web" security group for
# web servers (commented example included).
# ---------------------------------------------------------------------------
resource "proxmox_virtual_environment_firewall_rules" "vm" {
  # Make sure the VM firewall is enabled and the groups exist first.
  depends_on = [
    proxmox_virtual_environment_firewall_options.vm,
    proxmox_virtual_environment_cluster_firewall_security_group.mgmt,
  ]

  node_name = var.node_name
  vm_id     = var.vm_id

  # Attach the "mgmt" security group -> SSH + ping from your admin host.
  # This is your anti-lockout rule. Keep it.
  rule {
    security_group = proxmox_virtual_environment_cluster_firewall_security_group.mgmt.name
    comment        = "Management access (SSH + ping from admin host)"
    enabled        = true
  }

  # Allow all traffic from the trusted LAN alias (adjust or remove to taste).
  rule {
    type    = "in"
    action  = "ACCEPT"
    source  = "+${proxmox_virtual_environment_firewall_alias.lan.name}"
    log     = "nolog"
    comment = "Allow all inbound from trusted LAN"
    enabled = true
  }

  # ---- OPTIONAL: make this VM a public web server ----
  # Uncomment to allow HTTP/HTTPS from anywhere via the "web" group.
  # Remember to add proxmox_virtual_environment_cluster_firewall_security_group.web
  # to the depends_on list above as well.
  #
  # rule {
  #   security_group = proxmox_virtual_environment_cluster_firewall_security_group.web.name
  #   comment        = "Public web access (HTTP/HTTPS)"
  #   enabled        = true
  # }

  # NOTE: there is no explicit "deny the rest" rule -- the VM's DROP input
  # policy (section 5) already drops anything not matched above.
}
