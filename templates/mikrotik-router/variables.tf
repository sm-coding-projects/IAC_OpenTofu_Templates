# variables.tf
# Every value a NEW user might want to change lives here. Auth variables default
# to null so the provider can read ROS_* environment variables instead of having
# secrets in a file. Networking variables have homelab-friendly defaults.

# ---------------------------------------------------------------------------
# Authentication / connection (supply via ROS_* env vars - see README.md)
# ---------------------------------------------------------------------------

variable "ros_hosturl" {
  description = "Base REST API URL of the router, e.g. https://192.0.2.1. Leave null to use the ROS_HOSTURL environment variable. Must be the https:// URL of the www-ssl service."
  type        = string
  default     = null

  validation {
    # Only check the format when a value is actually provided (null = use env var).
    condition     = var.ros_hosturl == null || can(regex("^https://", var.ros_hosturl))
    error_message = "ros_hosturl must start with https:// (RouterOS REST requires the www-ssl service)."
  }
}

variable "ros_username" {
  description = "RouterOS API username. Leave as \"admin\" or override; can also come from ROS_USERNAME."
  type        = string
  default     = "admin"
}

variable "ros_password" {
  description = "RouterOS API password. Prefer supplying this via the ROS_PASSWORD environment variable rather than a file. Leave null to use the env var."
  type        = string
  default     = null
  sensitive   = true
}

variable "ros_insecure" {
  description = "Set true to skip TLS certificate verification. Required when the router uses the default self-signed certificate. Can also come from ROS_INSECURE."
  type        = bool
  default     = false
}

variable "ros_ca_certificate" {
  description = "Optional path to (or inline content of) a PEM CA certificate used to verify the router's TLS certificate. Leave null to skip. Only relevant when ros_insecure = false. Can also come from ROS_CA_CERTIFICATE."
  type        = string
  default     = null
}

# ---------------------------------------------------------------------------
# Interfaces and LAN bridge
# ---------------------------------------------------------------------------

variable "wan_interface" {
  description = "Name of the physical WAN/uplink interface (faces the internet). On most MikroTik units this is ether1."
  type        = string
  default     = "ether1"

  validation {
    condition     = length(trimspace(var.wan_interface)) > 0
    error_message = "wan_interface must not be empty."
  }
}

variable "lan_ports" {
  description = "Physical Ethernet ports to add to the LAN bridge. Do NOT include the WAN interface here."
  type        = list(string)
  default     = ["ether2", "ether3", "ether4"]

  validation {
    condition     = length(var.lan_ports) > 0
    error_message = "lan_ports must contain at least one interface."
  }

  validation {
    condition     = !contains(var.lan_ports, var.wan_interface)
    error_message = "lan_ports must not include the wan_interface - that would bridge your WAN into the LAN."
  }
}

variable "lan_bridge_name" {
  description = "Name of the LAN bridge interface that ties the LAN ports together."
  type        = string
  default     = "bridge-lan"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.lan_bridge_name))
    error_message = "lan_bridge_name may contain only letters, digits, dot, dash and underscore."
  }
}

# ---------------------------------------------------------------------------
# WAN uplink
# ---------------------------------------------------------------------------

variable "manage_wan_dhcp" {
  description = "Whether OpenTofu should run a DHCP client on the WAN interface to obtain a public IP and install a default route. Set true (default) for the common case where the ISP hands out an address via DHCP. Set false if you provision WAN addressing/default route some other way (static address, PPPoE, the factory ether1 DHCP client, etc.) - in that case this template does NOT manage WAN addressing and you must ensure the WAN already has an address and default route for masquerade/internet access to work."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Addressing
# ---------------------------------------------------------------------------

variable "lan_gateway_cidr" {
  description = "The router's own LAN IP in CIDR notation. This is the gateway clients use, e.g. 192.168.88.1/24."
  type        = string
  default     = "192.168.88.1/24"

  validation {
    # Validate IPv4 CIDR shape and octet/prefix ranges.
    condition = can(regex(
      "^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])/(3[0-2]|[12]?[0-9])$",
      var.lan_gateway_cidr
    ))
    error_message = "lan_gateway_cidr must be a valid IPv4 CIDR, e.g. 192.168.88.1/24."
  }
}

# ---------------------------------------------------------------------------
# DHCP
# ---------------------------------------------------------------------------

variable "dhcp_pool_ranges" {
  description = "IP range(s) the DHCP server hands out, e.g. 192.168.88.10-192.168.88.254. Multiple comma-separated ranges are allowed. Must sit inside the LAN subnet and exclude the gateway IP."
  type        = string
  default     = "192.168.88.10-192.168.88.254"

  validation {
    condition     = length(trimspace(var.dhcp_pool_ranges)) > 0
    error_message = "dhcp_pool_ranges must not be empty."
  }
}

variable "dhcp_lease_time" {
  description = "DHCP lease duration in RouterOS time format (e.g. 10m, 1h, 3d). 1h is a sensible homelab default."
  type        = string
  default     = "1h"

  validation {
    condition     = can(regex("^[0-9]+[smhdw]$", var.dhcp_lease_time))
    error_message = "dhcp_lease_time must be a RouterOS duration like 30m, 1h, or 3d (number followed by s/m/h/d/w)."
  }
}

# ---------------------------------------------------------------------------
# DNS
# ---------------------------------------------------------------------------

variable "dns_servers" {
  description = "Upstream DNS resolvers the router (and DHCP clients) use. Defaults to Cloudflare (1.1.1.1) and Quad9 (9.9.9.9)."
  type        = list(string)
  default     = ["1.1.1.1", "9.9.9.9"]

  validation {
    condition = alltrue([
      for s in var.dns_servers :
      can(regex("^((25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])$", s))
    ])
    error_message = "Every entry in dns_servers must be a valid IPv4 address."
  }

  validation {
    condition     = length(var.dns_servers) > 0
    error_message = "dns_servers must contain at least one resolver."
  }
}

variable "allow_remote_dns" {
  description = "Whether the router answers DNS queries received on its interfaces (acts as a LAN resolver). Keep false unless you intend the router to serve DNS; never expose this on the WAN side."
  type        = bool
  default     = false
}
