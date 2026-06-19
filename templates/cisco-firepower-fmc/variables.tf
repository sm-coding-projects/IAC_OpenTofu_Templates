# ---------------------------------------------------------------------------
# variables.tf
# ---------------------------------------------------------------------------
# All inputs for this template. Copy terraform.tfvars.example to
# terraform.tfvars and fill in the non-secret values. Supply secrets via the
# FMC_* environment variables instead of putting them in files.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Authentication (secrets) -- all default to null so the provider falls back
# to the matching FMC_* environment variable. Do NOT hardcode secrets.
#
# Use ONE auth style:
#   - Self-hosted FMC : fmc_url + fmc_username + fmc_password
#   - cdFMC / SCC     : fmc_url + fmc_token
# ---------------------------------------------------------------------------

variable "fmc_url" {
  description = "Base URL of the FMC / cdFMC / SCC, e.g. https://fmc.example.com. If null, the FMC_URL env var is used."
  type        = string
  default     = null

  validation {
    # Allow null (env-var fallback) or a proper http(s):// URL.
    condition     = var.fmc_url == null || can(regex("^https?://", var.fmc_url))
    error_message = "fmc_url must be a URL starting with http:// or https:// (or null to use FMC_URL)."
  }
}

variable "fmc_username" {
  description = "API username for SELF-HOSTED FMC. Leave null for cdFMC/SCC (use fmc_token instead). If null, the FMC_USERNAME env var is used."
  type        = string
  default     = null
}

variable "fmc_password" {
  description = "API password for SELF-HOSTED FMC. Leave null for cdFMC/SCC (use fmc_token instead). If null, the FMC_PASSWORD env var is used."
  type        = string
  default     = null
  sensitive   = true
}

variable "fmc_token" {
  description = "API/access token for cdFMC / Security Cloud Control. Leave null for self-hosted FMC (use username/password). If null, the FMC_TOKEN env var is used."
  type        = string
  default     = null
  sensitive   = true
}

variable "fmc_insecure" {
  description = "Skip TLS certificate verification. The PROVIDER DEFAULTS TO true (insecure); set this to false in production with a proper CA-trusted cert. If null, the FMC_INSECURE env var is used."
  type        = bool
  default     = null
}

variable "fmc_req_timeout" {
  description = "Per-request API timeout (e.g. '60s'). If null, the FMC_REQTIMEOUT env var is used. Increase for slow managers or long deploys."
  type        = string
  default     = null
}

variable "fmc_retries" {
  description = "Number of times the provider retries a failed API call. If null, the FMC_RETRIES env var is used (provider default is 3)."
  type        = number
  default     = null

  validation {
    condition     = var.fmc_retries == null || (var.fmc_retries >= 0 && var.fmc_retries <= 10)
    error_message = "fmc_retries must be between 0 and 10 (or null to use FMC_RETRIES)."
  }
}

# ---------------------------------------------------------------------------
# Managed FTD device
# ---------------------------------------------------------------------------
# The device must already be ONBOARDED to this FMC. We look it up by name with
# a data source so we never hardcode its UUID.
# ---------------------------------------------------------------------------

variable "device_name" {
  description = "Name of the FTD device as it appears in FMC (Devices > Device Management). Must already be onboarded to FMC."
  type        = string

  validation {
    condition     = length(trimspace(var.device_name)) > 0
    error_message = "device_name must not be empty."
  }
}

# ---------------------------------------------------------------------------
# Security zones (referenced by access rules)
# ---------------------------------------------------------------------------
# Zones already exist in FMC (Objects > Object Management > Interface). We look
# them up BY NAME with data sources so you only supply human-readable names,
# not UUIDs. Set these to the zone names configured on your FTD's interfaces.
# ---------------------------------------------------------------------------

variable "inside_zone_name" {
  description = "Name of the INSIDE (trusted/LAN) security zone in FMC."
  type        = string
  default     = "inside_zone"

  validation {
    condition     = length(trimspace(var.inside_zone_name)) > 0
    error_message = "inside_zone_name must not be empty."
  }
}

variable "outside_zone_name" {
  description = "Name of the OUTSIDE (untrusted/Internet) security zone in FMC."
  type        = string
  default     = "outside_zone"

  validation {
    condition     = length(trimspace(var.outside_zone_name)) > 0
    error_message = "outside_zone_name must not be empty."
  }
}

variable "dmz_zone_name" {
  description = "Name of the DMZ security zone in FMC."
  type        = string
  default     = "dmz_zone"

  validation {
    condition     = length(trimspace(var.dmz_zone_name)) > 0
    error_message = "dmz_zone_name must not be empty."
  }
}

# ---------------------------------------------------------------------------
# Network / host objects created by this template
# ---------------------------------------------------------------------------

variable "inside_subnet_cidr" {
  description = "CIDR of the inside/trusted subnet (creates an fmc_network object)."
  type        = string
  default     = "192.0.2.0/24"

  validation {
    condition     = can(cidrhost(var.inside_subnet_cidr, 0))
    error_message = "inside_subnet_cidr must be a valid CIDR block, e.g. 192.0.2.0/24."
  }
}

variable "dmz_subnet_cidr" {
  description = "CIDR of the DMZ subnet (creates an fmc_network object)."
  type        = string
  default     = "198.51.100.0/24"

  validation {
    condition     = can(cidrhost(var.dmz_subnet_cidr, 0))
    error_message = "dmz_subnet_cidr must be a valid CIDR block, e.g. 198.51.100.0/24."
  }
}

variable "dmz_server_ip" {
  description = "Single IP of a server in the DMZ (creates an fmc_host object), e.g. an app server reachable on the custom port."
  type        = string
  default     = "198.51.100.10"

  validation {
    # Basic IPv4 dotted-quad check; the FMC validates the address fully on apply.
    condition     = can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}$", var.dmz_server_ip))
    error_message = "dmz_server_ip must be a single IPv4 address, e.g. 198.51.100.10."
  }
}

# ---------------------------------------------------------------------------
# Custom application port (creates an fmc_port object + fmc_port_group)
# ---------------------------------------------------------------------------

variable "app_port_protocol" {
  description = "Transport protocol for the custom application port object. TCP or UDP."
  type        = string
  default     = "TCP"

  validation {
    condition     = contains(["TCP", "UDP"], upper(var.app_port_protocol))
    error_message = "app_port_protocol must be TCP or UDP."
  }
}

variable "app_port_number" {
  description = "TCP/UDP port number for the custom application port object (e.g. 8443)."
  type        = number
  default     = 8443

  validation {
    condition     = var.app_port_number >= 1 && var.app_port_number <= 65535
    error_message = "app_port_number must be between 1 and 65535."
  }
}

# ---------------------------------------------------------------------------
# Access control policy behaviour
# ---------------------------------------------------------------------------

variable "access_policy_name" {
  description = "Name of the access control policy created/managed by this template."
  type        = string
  default     = "tofu-edge-acp"

  validation {
    condition     = length(trimspace(var.access_policy_name)) > 0
    error_message = "access_policy_name must not be empty."
  }
}

variable "default_action" {
  description = "Default action for traffic that matches no rule. BLOCK is the secure default (deny-by-default)."
  type        = string
  default     = "BLOCK"

  validation {
    condition     = contains(["BLOCK", "TRUST", "PERMIT", "NETWORK_DISCOVERY", "INHERIT_FROM_PARENT"], var.default_action)
    error_message = "default_action must be one of: BLOCK, TRUST, PERMIT, NETWORK_DISCOVERY, INHERIT_FROM_PARENT."
  }
}

# ---------------------------------------------------------------------------
# Deployment toggle (opt-in -- see the LOCKOUT / DEPLOY warning in main.tf)
# ---------------------------------------------------------------------------

variable "enable_deploy" {
  description = "Opt-in switch that pushes pending changes to the FTD via fmc_device_deploy. FMC changes are INERT until deployed, and a deploy briefly affects the data plane. Leave false until your plan is reviewed; set true to deploy."
  type        = bool
  default     = false
}

variable "deployment_note" {
  description = "Free-text note attached to the deployment job (visible in FMC's deployment history)."
  type        = string
  default     = "Deployment initiated by OpenTofu (cisco-firepower-fmc template)"
}

variable "deploy_ignore_warning" {
  description = "If true, the deploy proceeds even when FMC raises non-blocking deployment WARNINGS. Set true only when you have reviewed and accept those warnings."
  type        = bool
  default     = false
}
