# ---------------------------------------------------------------------------
# variables.tf
# ---------------------------------------------------------------------------
# All inputs for this template. Auth variables default to null so the REST API
# token can be supplied via environment variables (see providers.tf + README).
# The policy variables (interfaces, subnets, hosts, ports, VIP addresses) have
# safe documentation-range defaults you should override in terraform.tfvars.
# ---------------------------------------------------------------------------

# ----- Authentication ------------------------------------------------------

variable "fortios_hostname" {
  description = "FortiGate management host or IP (no https:// scheme), e.g. fw01.example.com. Leave null to use the FORTIOS_ACCESS_HOSTNAME environment variable."
  type        = string
  default     = null

  validation {
    # Only validate when a value is supplied here. When null, the value comes
    # from FORTIOS_ACCESS_HOSTNAME and is handled by the provider. Reject a
    # value that mistakenly includes a URL scheme — this field wants a bare host.
    condition     = var.fortios_hostname == null || can(regex("^[A-Za-z0-9.:_-]+$", var.fortios_hostname))
    error_message = "fortios_hostname must be a bare host or IP (no http:// or https:// scheme, no path)."
  }
}

variable "fortios_token" {
  description = "FortiGate REST API access token. Leave null to use the FORTIOS_ACCESS_TOKEN environment variable (preferred — keeps the secret out of files)."
  type        = string
  default     = null
  sensitive   = true
}

variable "fortios_insecure" {
  description = "Skip TLS certificate verification when talking to the FortiGate. LAST-RESORT for a device with a factory self-signed cert. Leave null to use the FORTIOS_INSECURE environment variable."
  type        = bool
  nullable    = true
  default     = null
}

variable "fortios_vdom" {
  description = "Virtual Domain (VDOM) to manage. Single-VDOM devices use the default 'root'. Set to the target VDOM name on a multi-VDOM FortiGate."
  type        = string
  default     = "root"

  validation {
    condition     = length(trimspace(var.fortios_vdom)) > 0
    error_message = "fortios_vdom must be a non-empty VDOM name (e.g. 'root')."
  }
}

# ----- Interface names -----------------------------------------------------
# FortiGate interface names are the *system* names (e.g. "port1", "wan1",
# "internal", or an alias you configured). They are NOT free text — they must
# match an interface that already exists on the device.

variable "wan_interface" {
  description = "Egress / untrusted (WAN) interface name on the FortiGate, e.g. wan1 or port1."
  type        = string
  default     = "wan1"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.wan_interface))
    error_message = "wan_interface must be a valid FortiGate interface name (letters, digits, dot, underscore, hyphen)."
  }
}

variable "lan_interface" {
  description = "Internal / trusted (LAN) interface name on the FortiGate, e.g. internal or port2."
  type        = string
  default     = "port2"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.lan_interface))
    error_message = "lan_interface must be a valid FortiGate interface name (letters, digits, dot, underscore, hyphen)."
  }
}

variable "dmz_interface" {
  description = "DMZ interface name on the FortiGate where the published/NATed server lives, e.g. dmz or port3."
  type        = string
  default     = "port3"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.dmz_interface))
    error_message = "dmz_interface must be a valid FortiGate interface name (letters, digits, dot, underscore, hyphen)."
  }
}

# ----- Address objects -----------------------------------------------------

variable "lan_subnet" {
  description = "Internal LAN subnet (the source of outbound traffic), in CIDR notation, e.g. 192.0.2.0/24."
  type        = string
  default     = "192.0.2.0/24"

  validation {
    condition     = can(cidrhost(var.lan_subnet, 0))
    error_message = "lan_subnet must be valid CIDR notation, e.g. 192.0.2.0/24."
  }
}

variable "dmz_host_ip" {
  description = "IP address of the DMZ server reached by the inbound DMZ policy (a single host), e.g. 198.51.100.10."
  type        = string
  default     = "198.51.100.10"

  validation {
    condition     = can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", var.dmz_host_ip))
    error_message = "dmz_host_ip must be a single IPv4 address, e.g. 198.51.100.10."
  }
}

# ----- VIP (destination NAT / port forward) --------------------------------
# NOTE: the custom application service (fortios_firewallservice_custom.app_service)
# and the inbound WAN->DMZ policy are driven from vip_external_port below — the
# policy service must match the VIP's EXTERNAL (pre-NAT) port, so there is no
# separate app_tcp_port: the published port IS vip_external_port.

variable "vip_external_ip" {
  description = "Public/external IP that clients hit (the VIP external address, usually a WAN-side IP), e.g. 203.0.113.10."
  type        = string
  default     = "203.0.113.10"

  validation {
    condition     = can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", var.vip_external_ip))
    error_message = "vip_external_ip must be a single IPv4 address, e.g. 203.0.113.10."
  }
}

variable "vip_external_port" {
  description = "External (incoming) TCP port that the VIP listens on AND the published port the inbound WAN->DMZ policy matches (the policy service is built from this pre-NAT port), e.g. 443."
  type        = number
  default     = 443

  validation {
    condition     = var.vip_external_port >= 1 && var.vip_external_port <= 65535
    error_message = "vip_external_port must be a TCP port in the range 1-65535."
  }
}

variable "vip_mapped_ip" {
  description = "Internal IP the VIP forwards to (the real server behind the FortiGate), e.g. 198.51.100.10."
  type        = string
  default     = "198.51.100.10"

  validation {
    condition     = can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", var.vip_mapped_ip))
    error_message = "vip_mapped_ip must be a single IPv4 address, e.g. 198.51.100.10."
  }
}

variable "vip_mapped_port" {
  description = "Internal (mapped) TCP port the VIP forwards traffic to on the real server, e.g. 8443."
  type        = number
  default     = 8443

  validation {
    condition     = var.vip_mapped_port >= 1 && var.vip_mapped_port <= 65535
    error_message = "vip_mapped_port must be a TCP port in the range 1-65535."
  }
}

# ----- Static route --------------------------------------------------------

variable "static_route_dst" {
  description = "Destination network for the example static route, in CIDR notation, e.g. 203.0.113.0/24."
  type        = string
  default     = "203.0.113.0/24"

  validation {
    condition     = can(cidrhost(var.static_route_dst, 0))
    error_message = "static_route_dst must be valid CIDR notation, e.g. 203.0.113.0/24."
  }
}

variable "static_route_gateway" {
  description = "Next-hop gateway IP for the example static route, e.g. 192.0.2.1."
  type        = string
  default     = "192.0.2.1"

  validation {
    condition     = can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", var.static_route_gateway))
    error_message = "static_route_gateway must be a single IPv4 address, e.g. 192.0.2.1."
  }
}
