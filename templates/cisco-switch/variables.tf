# variables.tf
# ---------------------------------------------------------------------------
# All inputs for this template. Set them in terraform.tfvars (copy the example
# file) or, for the secrets, via IOSXE_* environment variables.
# ---------------------------------------------------------------------------

# --- Connection / authentication -------------------------------------------

variable "iosxe_url" {
  description = "Base RESTCONF URL of the IOS-XE switch, e.g. https://switch.example.com. Leave null to use the IOSXE_URL environment variable."
  type        = string
  default     = null

  validation {
    # Only enforce the format when a value is actually provided (null = env var).
    condition     = var.iosxe_url == null || can(regex("^https://", var.iosxe_url))
    error_message = "iosxe_url must start with https:// (RESTCONF runs over HTTPS)."
  }
}

variable "iosxe_username" {
  description = "Username of a local IOS-XE user with privilege 15. Leave null to use the IOSXE_USERNAME environment variable."
  type        = string
  default     = null
}

variable "iosxe_password" {
  description = "Password for the IOS-XE user. NEVER hardcode this; prefer the IOSXE_PASSWORD environment variable. Leave null to use it."
  type        = string
  default     = null
  sensitive   = true
}

variable "iosxe_insecure" {
  description = "Skip TLS certificate verification (true for the switch's default self-signed cert; the switch has a trusted certificate when set to false). Leave null to use the IOSXE_INSECURE environment variable."
  type        = bool
  default     = null
}

# --- Interface type ---------------------------------------------------------

variable "interface_type" {
  description = "IOS-XE interface family used for the access and trunk ports. The provider stores the type separately from the numeric port id."
  type        = string
  default     = "GigabitEthernet"

  validation {
    condition = contains([
      "GigabitEthernet", "TwoGigabitEthernet", "FiveGigabitEthernet",
      "TenGigabitEthernet", "TwentyFiveGigE", "FortyGigabitEthernet",
      "FiftyGigabitEthernet", "HundredGigE", "TwoHundredGigE", "FourHundredGigE",
    ], var.interface_type)
    error_message = "interface_type must be a valid IOS-XE interface family (e.g. GigabitEthernet, TenGigabitEthernet)."
  }
}

# --- Data VLAN --------------------------------------------------------------

variable "data_vlan_id" {
  description = "VLAN ID for regular user/data traffic."
  type        = number
  default     = 10

  validation {
    condition     = var.data_vlan_id >= 1 && var.data_vlan_id <= 4094
    error_message = "data_vlan_id must be between 1 and 4094."
  }
}

variable "data_vlan_name" {
  description = "Human-readable name for the data VLAN."
  type        = string
  default     = "DATA"

  validation {
    # IOS-XE VLAN names are limited to 32 characters and avoid spaces.
    condition     = can(regex("^[A-Za-z0-9_-]{1,32}$", var.data_vlan_name))
    error_message = "data_vlan_name must be 1-32 characters: letters, digits, hyphen or underscore (no spaces)."
  }
}

# --- Voice / Guest VLAN -----------------------------------------------------

variable "voice_vlan_id" {
  description = "VLAN ID for voice (IP phones) or guest traffic."
  type        = number
  default     = 20

  validation {
    condition     = var.voice_vlan_id >= 1 && var.voice_vlan_id <= 4094
    error_message = "voice_vlan_id must be between 1 and 4094."
  }
}

variable "voice_vlan_name" {
  description = "Human-readable name for the voice/guest VLAN."
  type        = string
  default     = "VOICE"

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,32}$", var.voice_vlan_name))
    error_message = "voice_vlan_name must be 1-32 characters: letters, digits, hyphen or underscore (no spaces)."
  }
}

# --- Access interface -------------------------------------------------------

variable "access_interface" {
  description = "Full name of the access (end-device) interface, e.g. GigabitEthernet1/0/1. The interface_type prefix is stripped automatically to get the port id."
  type        = string
  default     = "GigabitEthernet1/0/1"

  validation {
    # Must be the interface family followed by a numeric id like 1/0/1.
    condition     = can(regex("^[A-Za-z]+[0-9]+(/[0-9]+)*$", var.access_interface))
    error_message = "access_interface must be a full interface name such as GigabitEthernet1/0/1."
  }
}

variable "access_vlan" {
  description = "VLAN ID assigned to the access interface (typically the data VLAN)."
  type        = number
  default     = 10

  validation {
    condition     = var.access_vlan >= 1 && var.access_vlan <= 4094
    error_message = "access_vlan must be between 1 and 4094."
  }
}

# --- Trunk interface --------------------------------------------------------

variable "trunk_interface" {
  description = "Full name of the trunk (uplink) interface, e.g. GigabitEthernet1/0/24. The interface_type prefix is stripped automatically to get the port id."
  type        = string
  default     = "GigabitEthernet1/0/24"

  validation {
    condition     = can(regex("^[A-Za-z]+[0-9]+(/[0-9]+)*$", var.trunk_interface))
    error_message = "trunk_interface must be a full interface name such as GigabitEthernet1/0/24."
  }
}

variable "trunk_allowed_vlans" {
  description = "Comma-separated list of VLAN IDs allowed on the trunk, e.g. \"10,20\"."
  type        = string
  default     = "10,20"

  validation {
    # Accept a comma-separated list of VLAN IDs (ranges like 10-20 also allowed).
    condition     = can(regex("^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$", var.trunk_allowed_vlans))
    error_message = "trunk_allowed_vlans must be a comma-separated list of VLAN IDs, e.g. \"10,20\" or \"10-20,30\"."
  }
}
