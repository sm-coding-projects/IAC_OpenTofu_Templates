# variables.tf
# -----------------------------------------------------------------------------
# All inputs for the MikroTik bridge-VLAN-filtering template.
# Auth variables default to null so the provider can read ROS_* env vars instead
# (see providers.tf and the README). Everything else has a safe default plus a
# validation block to keep a newcomer out of trouble.
# -----------------------------------------------------------------------------

# --- Authentication / connection --------------------------------------------
# Leave these null and export the ROS_* environment variables instead, OR set
# them in terraform.tfvars. Never commit real credentials.

variable "ros_hosturl" {
  description = "RouterOS REST API base URL, e.g. https://192.0.2.1. If null, the provider reads $ROS_HOSTURL."
  type        = string
  default     = null

  validation {
    # Only validate the format when a value is actually provided.
    condition     = var.ros_hosturl == null || can(regex("^https?://", var.ros_hosturl))
    error_message = "ros_hosturl must start with http:// or https:// (https is strongly recommended)."
  }
}

variable "ros_username" {
  description = "RouterOS login username. If null, the provider reads $ROS_USERNAME."
  type        = string
  default     = null
}

variable "ros_password" {
  description = "RouterOS login password. If null, the provider reads $ROS_PASSWORD. Prefer the env var over tfvars."
  type        = string
  default     = null
  sensitive   = true
}

variable "ros_insecure" {
  description = "Skip TLS certificate verification (useful for the default self-signed RouterOS cert). If null, the provider reads $ROS_INSECURE."
  type        = bool
  default     = null
}

# --- Bridge ------------------------------------------------------------------

variable "bridge_name" {
  description = "Name of the bridge interface that owns all switched ports and VLANs."
  type        = string
  default     = "bridge1"

  validation {
    condition     = length(var.bridge_name) > 0
    error_message = "bridge_name must not be empty."
  }
}

variable "enable_vlan_filtering" {
  description = "Globally enable 802.1Q VLAN filtering on the bridge. READ THE README LOCKOUT WARNING before setting this true on a live device you reach through this bridge. Defaults to false: apply once to build the bridge/ports/VLAN tables, verify your management path, THEN flip this to true."
  type        = bool
  default     = false
}

# --- VLAN IDs ----------------------------------------------------------------

variable "management_vlan_id" {
  description = "Management VLAN used to reach the switch CPU. The bridge is added as a TAGGED member of this VLAN so you do not lose access when filtering turns on."
  type        = number
  default     = 1

  validation {
    condition     = var.management_vlan_id >= 1 && var.management_vlan_id <= 4094
    error_message = "management_vlan_id must be between 1 and 4094."
  }
}

variable "data_vlan_id" {
  description = "Primary data VLAN for regular client/workstation ports."
  type        = number
  default     = 10

  validation {
    condition     = var.data_vlan_id >= 1 && var.data_vlan_id <= 4094
    error_message = "data_vlan_id must be between 1 and 4094."
  }
}

variable "voice_or_guest_vlan_id" {
  description = "A second VLAN for voice phones or guest devices, kept separate from the data VLAN."
  type        = number
  default     = 20

  validation {
    condition     = var.voice_or_guest_vlan_id >= 1 && var.voice_or_guest_vlan_id <= 4094
    error_message = "voice_or_guest_vlan_id must be between 1 and 4094."
  }
}

# --- Ports -------------------------------------------------------------------

variable "access_ports" {
  description = "Map of interface name => access VLAN id. Each listed port becomes an UNTAGGED access port carrying exactly that one VLAN (its PVID). VLAN ids must match one of the VLAN id variables above."
  type        = map(number)
  default = {
    "ether2" = 10
    "ether3" = 10
    "ether4" = 20
  }

  validation {
    condition     = alltrue([for v in values(var.access_ports) : v >= 1 && v <= 4094])
    error_message = "Every access VLAN id in access_ports must be between 1 and 4094."
  }

  validation {
    condition     = alltrue([for v in values(var.access_ports) : contains([var.management_vlan_id, var.data_vlan_id, var.voice_or_guest_vlan_id], v)])
    error_message = "Every access_ports VLAN id must equal management_vlan_id, data_vlan_id, or voice_or_guest_vlan_id."
  }
}

variable "trunk_ports" {
  description = "List of interface names that carry ALL VLANs as TAGGED traffic (uplinks to a router or another switch). Do NOT also list these in access_ports."
  type        = list(string)
  default     = ["ether1"]

  validation {
    condition     = length(var.trunk_ports) == length(distinct(var.trunk_ports))
    error_message = "trunk_ports must not contain duplicate interface names."
  }

  validation {
    condition     = length(setintersection(toset(var.trunk_ports), toset(keys(var.access_ports)))) == 0
    error_message = "An interface cannot appear in both access_ports and trunk_ports."
  }
}
