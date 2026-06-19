# ---------------------------------------------------------------------------
# variables.tf
# ---------------------------------------------------------------------------
# All inputs for this template. Auth variables default to null so secrets can
# be supplied via environment variables (see providers.tf and README.md). The
# policy variables (vsys, zone names, subnets/hosts, service ports) have safe,
# documentation-only defaults you override in terraform.tfvars.
# ---------------------------------------------------------------------------

# ----- Authentication ------------------------------------------------------

variable "panos_hostname" {
  description = "Hostname or IP of the PAN-OS NGFW (or Panorama). Leave null to use the PANOS_HOSTNAME environment variable."
  type        = string
  default     = null

  validation {
    # Only validate the format when a value is actually provided here. When
    # null, the value comes from PANOS_HOSTNAME and is checked by the provider.
    # Accept a bare hostname/FQDN or an IP — NOT a URL (no scheme/path).
    condition     = var.panos_hostname == null || can(regex("^[A-Za-z0-9.:_-]+$", var.panos_hostname))
    error_message = "panos_hostname must be a bare hostname, FQDN, or IP (no http(s):// scheme and no path), e.g. fw01.example.com."
  }
}

variable "panos_api_key" {
  description = "PAN-OS API key (PREFERRED auth). Leave null to use the PANOS_API_KEY environment variable — keeps the secret out of files. See README.md for how to generate it."
  type        = string
  default     = null
  sensitive   = true
}

variable "panos_username" {
  description = "PAN-OS admin username (ALTERNATIVE auth, used only if no API key is set). Leave null to use the PANOS_USERNAME environment variable."
  type        = string
  default     = null
}

variable "panos_password" {
  description = "PAN-OS admin password (paired with panos_username). Leave null to use the PANOS_PASSWORD environment variable (preferred — keeps the secret out of files)."
  type        = string
  default     = null
  sensitive   = true
}

variable "panos_skip_verify_certificate" {
  description = "Skip TLS certificate verification when talking to PAN-OS. Enable ONLY for a lab firewall with a self-signed cert. Leave null to use the PANOS_SKIP_VERIFY_CERTIFICATE environment variable."
  type        = bool
  nullable    = true
  default     = null
}

# ----- Placement (vsys) ----------------------------------------------------

variable "vsys" {
  description = "Virtual System (vsys) that all objects/policies are created in on a STANDALONE firewall. Most firewalls have a single vsys named 'vsys1'. For PANORAMA you would instead target a device group/template — see comments in main.tf."
  type        = string
  default     = "vsys1"

  validation {
    condition     = can(regex("^vsys[0-9]+$", var.vsys))
    error_message = "vsys must be a PAN-OS Virtual System name like 'vsys1', 'vsys2', etc."
  }
}

# ----- Zone names ----------------------------------------------------------

variable "trust_zone" {
  description = "Name of the internal/trusted security zone (LAN side)."
  type        = string
  default     = "trust"

  validation {
    condition     = length(var.trust_zone) > 0 && length(var.trust_zone) <= 31
    error_message = "trust_zone must be a non-empty PAN-OS zone name of at most 31 characters."
  }
}

variable "untrust_zone" {
  description = "Name of the external/untrusted security zone (Internet/WAN side)."
  type        = string
  default     = "untrust"

  validation {
    condition     = length(var.untrust_zone) > 0 && length(var.untrust_zone) <= 31
    error_message = "untrust_zone must be a non-empty PAN-OS zone name of at most 31 characters."
  }
}

variable "dmz_zone" {
  description = "Name of the DMZ security zone (public-facing servers)."
  type        = string
  default     = "dmz"

  validation {
    condition     = length(var.dmz_zone) > 0 && length(var.dmz_zone) <= 31
    error_message = "dmz_zone must be a non-empty PAN-OS zone name of at most 31 characters."
  }
}

# ----- Address objects -----------------------------------------------------

variable "internal_subnet" {
  description = "Internal/trusted subnet in CIDR notation (used as the 'internal-net' address object and the source of outbound source-NAT)."
  type        = string
  default     = "192.0.2.0/24"

  validation {
    # Require valid CIDR — guards against typos that would silently widen scope.
    condition     = can(cidrhost(var.internal_subnet, 0))
    error_message = "internal_subnet must be valid CIDR notation, e.g. 192.0.2.0/24."
  }
}

variable "admin_host" {
  description = "Single trusted admin host in CIDR /32 notation (the 'admin-host' address object). Used to scope management/allow rules to one machine."
  type        = string
  default     = "192.0.2.10/32"

  validation {
    # Enforce a /32 single-host so management rules cannot accidentally widen.
    condition     = can(cidrhost(var.admin_host, 0)) && endswith(var.admin_host, "/32")
    error_message = "admin_host must be a single IPv4 host in CIDR /32 notation, e.g. 192.0.2.10/32."
  }
}

variable "dmz_web_host" {
  description = "Private IP (CIDR /32) of the DMZ web server that inbound destination-NAT forwards to."
  type        = string
  default     = "198.51.100.10/32"

  validation {
    condition     = can(cidrhost(var.dmz_web_host, 0)) && endswith(var.dmz_web_host, "/32")
    error_message = "dmz_web_host must be a single IPv4 host in CIDR /32 notation, e.g. 198.51.100.10/32."
  }
}

variable "public_service_ip" {
  description = "Public IP (CIDR /32) on the untrust side that the inbound destination-NAT rule matches (the address clients connect to)."
  type        = string
  default     = "203.0.113.10/32"

  validation {
    condition     = can(cidrhost(var.public_service_ip, 0)) && endswith(var.public_service_ip, "/32")
    error_message = "public_service_ip must be a single IPv4 host in CIDR /32 notation, e.g. 203.0.113.10/32."
  }
}

# ----- Service (port) objects ----------------------------------------------

variable "custom_tcp_port" {
  description = "Destination TCP port for the custom 'svc-custom-tcp' service object (e.g. an internal app port)."
  type        = number
  default     = 8443

  validation {
    condition     = var.custom_tcp_port >= 1 && var.custom_tcp_port <= 65535
    error_message = "custom_tcp_port must be a port number in the range 1-65535."
  }
}

variable "custom_udp_port" {
  description = "Destination UDP port for the custom 'svc-custom-udp' service object."
  type        = number
  default     = 51820

  validation {
    condition     = var.custom_udp_port >= 1 && var.custom_udp_port <= 65535
    error_message = "custom_udp_port must be a port number in the range 1-65535."
  }
}

# ----- Egress / NAT --------------------------------------------------------

variable "egress_interface" {
  description = "Name of the untrust-side egress interface used by the outbound source-NAT rule (dynamic-ip-and-port translates to this interface's address). PAN-OS interface name such as 'ethernet1/1'."
  type        = string
  default     = "ethernet1/1"

  validation {
    condition     = can(regex("^(ethernet[0-9]+/[0-9]+(\\.[0-9]+)?|ae[0-9]+(\\.[0-9]+)?|tunnel\\.[0-9]+|loopback\\.[0-9]+|vlan(\\.[0-9]+)?)$", var.egress_interface))
    error_message = "egress_interface must be a PAN-OS interface name like ethernet1/1, ethernet1/1.10, ae1, tunnel.1, loopback.1, or vlan.10."
  }
}
