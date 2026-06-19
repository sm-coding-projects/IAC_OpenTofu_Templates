# ---------------------------------------------------------------------------
# variables.tf
# ---------------------------------------------------------------------------
# All inputs for this template. Copy terraform.tfvars.example to
# terraform.tfvars and fill in the non-secret values. Supply secrets via
# the PROXMOX_VE_* environment variables instead of putting them in files.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Authentication (secrets) -- all default to null so the provider falls back
# to the matching PROXMOX_VE_* environment variable. Do NOT hardcode secrets.
# ---------------------------------------------------------------------------

variable "pve_endpoint" {
  description = "Proxmox VE API endpoint, e.g. https://pve.example.com:8006/. If null, the PROXMOX_VE_ENDPOINT env var is used."
  type        = string
  default     = null

  validation {
    # Allow null (env-var fallback) or a proper https:// URL.
    condition     = var.pve_endpoint == null || can(regex("^https?://", var.pve_endpoint))
    error_message = "pve_endpoint must be a URL starting with http:// or https:// (or null to use PROXMOX_VE_ENDPOINT)."
  }
}

variable "pve_api_token" {
  description = "Proxmox API token in the form 'user@realm!tokenid=secret'. If null, the PROXMOX_VE_API_TOKEN env var is used. Preferred auth method."
  type        = string
  default     = null
  sensitive   = true
}

variable "pve_username" {
  description = "Proxmox username (user@realm) for password auth. Leave null and use an API token instead. If null, the PROXMOX_VE_USERNAME env var is used."
  type        = string
  default     = null
}

variable "pve_password" {
  description = "Proxmox password for password auth. If null, the PROXMOX_VE_PASSWORD env var is used. Prefer an API token over this."
  type        = string
  default     = null
  sensitive   = true
}

variable "pve_insecure" {
  description = "Skip TLS certificate verification. If null, the PROXMOX_VE_INSECURE env var is used. Set true ONLY for homelabs with self-signed certs."
  type        = bool
  default     = null
}

# ---------------------------------------------------------------------------
# Target VM the firewall is applied to
# ---------------------------------------------------------------------------

variable "node_name" {
  description = "Name of the Proxmox node hosting the VM to protect (e.g. 'pve')."
  type        = string

  validation {
    condition     = length(trimspace(var.node_name)) > 0
    error_message = "node_name must not be empty."
  }
}

variable "vm_id" {
  description = "Numeric ID of the VM to protect with per-VM firewall rules (e.g. 100)."
  type        = number

  validation {
    # Proxmox VM/CT IDs must be >= 100 and within the supported range.
    condition     = var.vm_id >= 100 && var.vm_id <= 999999999
    error_message = "vm_id must be an integer >= 100 (Proxmox reserves IDs below 100)."
  }
}

# ---------------------------------------------------------------------------
# Network / access definitions
# ---------------------------------------------------------------------------

variable "lan_cidr" {
  description = "CIDR of your trusted LAN, used to build the 'lan' firewall alias."
  type        = string
  default     = "192.168.0.0/16"

  validation {
    condition     = can(cidrhost(var.lan_cidr, 0))
    error_message = "lan_cidr must be a valid CIDR block, e.g. 192.168.0.0/16."
  }
}

variable "admin_source_cidr" {
  description = "CIDR of your trusted management source (your admin workstation/jump host). SSH and ICMP will be allowed from here. Use a /32 for a single host."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_source_cidr, 0))
    error_message = "admin_source_cidr must be a valid CIDR block, e.g. 192.0.2.10/32."
  }
}

variable "ssh_port" {
  description = "TCP port that SSH listens on for the protected VM."
  type        = number
  default     = 22

  validation {
    condition     = var.ssh_port >= 1 && var.ssh_port <= 65535
    error_message = "ssh_port must be between 1 and 65535."
  }
}

# ---------------------------------------------------------------------------
# Cluster-level firewall behaviour
# ---------------------------------------------------------------------------

variable "enable_cluster_firewall" {
  description = "Master switch that enables the firewall cluster-wide. Per-VM rules only take effect when this is true (and the VM firewall is enabled)."
  type        = bool
  default     = true
}

variable "default_input_policy" {
  description = "Default INPUT policy at the cluster level. DROP is the secure default (deny inbound unless explicitly allowed)."
  type        = string
  default     = "DROP"

  validation {
    condition     = contains(["ACCEPT", "REJECT", "DROP"], var.default_input_policy)
    error_message = "default_input_policy must be one of: ACCEPT, REJECT, DROP."
  }
}

variable "default_output_policy" {
  description = "Default OUTPUT policy at the cluster level. ACCEPT is typical so guests can reach the internet/services."
  type        = string
  default     = "ACCEPT"

  validation {
    condition     = contains(["ACCEPT", "REJECT", "DROP"], var.default_output_policy)
    error_message = "default_output_policy must be one of: ACCEPT, REJECT, DROP."
  }
}
