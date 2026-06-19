# ---------------------------------------------------------------------------
# variables.tf
# ---------------------------------------------------------------------------
# All inputs for this template. Auth variables default to null so secrets can
# be supplied via environment variables (see providers.tf and README.md).
# The firewall-policy variables (interfaces, admin source, admin ports) have
# safe defaults you can override in terraform.tfvars.
# ---------------------------------------------------------------------------

# ----- Authentication ------------------------------------------------------

variable "opn_uri" {
  description = "Base URL of the OPNsense API, e.g. https://opnsense.example.com. Leave null to use the OPNSENSE_URI environment variable."
  type        = string
  default     = null

  validation {
    # Only validate the format when a value is actually provided here. When
    # null, the value comes from OPNSENSE_URI and is checked by the provider.
    condition     = var.opn_uri == null || can(regex("^https?://", var.opn_uri))
    error_message = "opn_uri must start with http:// or https:// (https strongly recommended)."
  }
}

variable "opn_api_key" {
  description = "OPNsense API key. Leave null to use the OPNSENSE_API_KEY environment variable (preferred — keeps the secret out of files)."
  type        = string
  default     = null
  sensitive   = true
}

variable "opn_api_secret" {
  description = "OPNsense API secret. Leave null to use the OPNSENSE_API_SECRET environment variable (preferred — keeps the secret out of files)."
  type        = string
  default     = null
  sensitive   = true
}

variable "opn_allow_insecure" {
  description = "Skip TLS certificate verification when talking to the OPNsense API. Only enable for a lab with a self-signed cert. Leave null to use the OPNSENSE_ALLOW_INSECURE environment variable."
  type        = bool
  nullable    = true
  default     = null
}

# ----- Firewall policy inputs ----------------------------------------------

variable "lan_interface" {
  description = "OPNsense interface name (NOT the description) that the LAN-side admin rules attach to. This is the internal name such as 'lan', 'opt1', etc."
  type        = string
  default     = "lan"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.lan_interface))
    error_message = "lan_interface must be a lowercase OPNsense interface name like 'lan' or 'opt1' (letters, digits, underscores; starts with a letter)."
  }
}

variable "wan_interface" {
  description = "OPNsense interface name (NOT the description) for the WAN/uplink side, used by the LAN->WAN web rule. Internal name such as 'wan', 'opt2', etc."
  type        = string
  default     = "wan"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.wan_interface))
    error_message = "wan_interface must be a lowercase OPNsense interface name like 'wan' or 'opt2' (letters, digits, underscores; starts with a letter)."
  }
}

variable "admin_source" {
  description = "Trusted admin host or network allowed to reach the firewall's management ports, e.g. 192.0.2.10/32 (single host) or 192.0.2.0/24 (subnet)."
  type        = string
  default     = "192.0.2.0/24"

  validation {
    # Require CIDR notation (host = /32 for IPv4, /128 for IPv6). This prevents
    # the foot-gun of accidentally opening management to a wider range.
    condition     = can(cidrhost(var.admin_source, 0))
    error_message = "admin_source must be valid CIDR notation, e.g. 192.0.2.10/32 for a single host or 192.0.2.0/24 for a subnet."
  }
}

variable "admin_ports" {
  description = "TCP ports on the firewall that the admin source may reach (management). Defaults to SSH (22) and the HTTPS web UI (443)."
  type        = list(string)
  default     = ["22", "443"]

  validation {
    condition     = length(var.admin_ports) > 0
    error_message = "admin_ports must contain at least one port."
  }

  validation {
    # Shape/syntax check first: each entry must be all digits, optionally a
    # range "lo:hi". This also guards the range check below against non-numeric
    # input (so tonumber() never errors on something like "abc").
    condition = alltrue([
      for p in var.admin_ports :
      can(regex("^[0-9]{1,5}(:[0-9]{1,5})?$", p))
    ])
    error_message = "Each admin_ports entry must be digits only, as a single port (e.g. 22) or a range like 8000:8100."
  }

  validation {
    # Range check: every numeric part of every entry must be a real port in
    # 1..65535. This rejects 0, 65536, 99999, etc. that the regex alone allows.
    # The regex validation above guarantees parts are numeric before tonumber().
    condition = alltrue([
      for p in var.admin_ports :
      can(regex("^[0-9]{1,5}(:[0-9]{1,5})?$", p)) &&
      alltrue([
        for part in split(":", p) :
        tonumber(part) >= 1 && tonumber(part) <= 65535
      ])
    ])
    error_message = "Each admin_ports entry must be a port number in the range 1-65535 (ranges like 8000:8100 must have both ends in range)."
  }
}
