# =============================================================================
# proxmox-vm module - variables.tf
# All inputs the caller can set. Required variables have no default; everything
# else has a sensible default and, where it prevents a foot-gun, a validation.
# =============================================================================

# -----------------------------------------------------------------------------
# Identity (required)
# -----------------------------------------------------------------------------
variable "vm_name" {
  description = "Display name for the VM as it appears in the Proxmox UI."
  type        = string
}

variable "node_name" {
  description = "Target Proxmox node to create the VM on, e.g. \"pve\"."
  type        = string
}

variable "template_id" {
  description = "vm_id of the existing template to CLONE this VM from."
  type        = number
}

variable "vm_id" {
  description = "Explicit VM id to assign. Leave null to let Proxmox pick the next free id."
  type        = number
  default     = null
}

variable "description" {
  description = "Free-form description stored on the VM."
  type        = string
  default     = "Managed by OpenTofu"
}

variable "tags" {
  description = "List of tags to apply to the VM (visible/searchable in the Proxmox UI)."
  type        = list(string)
  default     = []
}

# -----------------------------------------------------------------------------
# Compute
# -----------------------------------------------------------------------------
variable "cores" {
  description = "Number of CPU cores per socket."
  type        = number
  default     = 2

  validation {
    condition     = var.cores >= 1 && var.cores <= 128
    error_message = "cores must be between 1 and 128."
  }
}

variable "sockets" {
  description = "Number of CPU sockets. Total vCPUs = cores * sockets."
  type        = number
  default     = 1

  validation {
    condition     = var.sockets >= 1 && var.sockets <= 4
    error_message = "sockets must be between 1 and 4."
  }
}

variable "cpu_type" {
  description = "Emulated CPU type. Use \"host\" for maximum performance, or \"x86-64-v2-AES\" for live-migration safety across dissimilar hosts."
  type        = string
  default     = "x86-64-v2-AES"
}

variable "memory" {
  description = "Dedicated memory in MiB."
  type        = number
  default     = 2048

  validation {
    condition     = var.memory >= 16
    error_message = "memory must be at least 16 MiB."
  }
}

# -----------------------------------------------------------------------------
# Storage
# -----------------------------------------------------------------------------
variable "disk_size" {
  description = "Primary disk size in GiB."
  type        = number
  default     = 20

  validation {
    condition     = var.disk_size >= 1
    error_message = "disk_size must be at least 1 GiB."
  }
}

variable "datastore_id" {
  description = "Proxmox datastore (storage) id to place the disk and cloud-init drive on."
  type        = string
  default     = "local-lvm"
}

variable "disk_interface" {
  description = "Disk bus/slot, e.g. \"scsi0\", \"virtio0\", \"sata0\"."
  type        = string
  default     = "scsi0"
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------
variable "network_bridge" {
  description = "Proxmox bridge to attach the primary NIC to, e.g. \"vmbr0\"."
  type        = string
  default     = "vmbr0"
}

variable "vlan_id" {
  description = "VLAN tag for the primary NIC. Leave null for an untagged (access) port."
  type        = number
  default     = null

  validation {
    condition     = var.vlan_id == null || (var.vlan_id >= 1 && var.vlan_id <= 4094)
    error_message = "vlan_id must be null or between 1 and 4094."
  }
}

variable "ipv4_address" {
  description = "Primary IPv4 config: \"dhcp\" or a static CIDR like \"192.0.2.50/24\"."
  type        = string
  default     = "dhcp"

  validation {
    condition     = var.ipv4_address == "dhcp" || can(regex("^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])/(3[0-2]|[12]?[0-9])$", var.ipv4_address))
    error_message = "ipv4_address must be \"dhcp\" or a valid IPv4 CIDR like 192.0.2.50/24."
  }
}

variable "ipv4_gateway" {
  description = "IPv4 default gateway. Required only when ipv4_address is a static CIDR; ignored for dhcp."
  type        = string
  default     = null

  validation {
    condition     = var.ipv4_gateway == null || can(regex("^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])$", var.ipv4_gateway))
    error_message = "ipv4_gateway must be null or a valid IPv4 address like 192.0.2.1."
  }

  validation {
    condition     = var.ipv4_address == "dhcp" || var.ipv4_gateway != null
    error_message = "ipv4_gateway is required when ipv4_address is a static CIDR."
  }
}

variable "dns_servers" {
  description = "List of DNS server IP addresses for the guest. Empty list keeps the image/DHCP default."
  type        = list(string)
  default     = []
}

# -----------------------------------------------------------------------------
# Cloud-init user
# -----------------------------------------------------------------------------
variable "username" {
  description = "Cloud-init login user created on first boot."
  type        = string
  default     = "tofu"
}

variable "ssh_public_keys" {
  description = "List of SSH public keys to install as authorized_keys for the cloud-init user."
  type        = list(string)
  default     = []
}

variable "vm_password" {
  description = "Optional cloud-init password for the login user. Leave null for key-only login (recommended)."
  type        = string
  default     = null
  sensitive   = true
}

# -----------------------------------------------------------------------------
# Agent and power
# -----------------------------------------------------------------------------
variable "agent_enabled" {
  description = "Enable the QEMU guest agent (needed to report guest IPs and for clean shutdowns). Requires qemu-guest-agent in the image."
  type        = bool
  default     = true
}

variable "started" {
  description = "Whether the VM should be running after apply."
  type        = bool
  default     = true
}

variable "start_on_boot" {
  description = "Whether the VM auto-starts when the Proxmox node boots."
  type        = bool
  default     = true
}
