# =============================================================================
# variables.tf
# -----------------------------------------------------------------------------
# Every input the template accepts. Auth/credential variables default to null
# so they can be supplied via PROXMOX_VE_* environment variables instead of a
# file on disk. VM-shape variables have safe defaults so a minimal tfvars works.
# =============================================================================

# -----------------------------------------------------------------------------
# Proxmox connection / authentication
# -----------------------------------------------------------------------------

variable "pve_endpoint" {
  description = "Proxmox VE API endpoint URL, e.g. https://pve.example.com:8006/. Leave null to use the PROXMOX_VE_ENDPOINT environment variable."
  type        = string
  default     = null

  validation {
    # Only validate the format when a value is actually provided.
    condition     = var.pve_endpoint == null || can(regex("^https?://", var.pve_endpoint))
    error_message = "pve_endpoint must be a URL starting with http:// or https:// (e.g. https://pve.example.com:8006/)."
  }
}

variable "pve_api_token" {
  description = "Proxmox API token in the form 'user@realm!tokenid=uuid'. Leave null to use the PROXMOX_VE_API_TOKEN environment variable. Treated as a secret."
  type        = string
  default     = null
  sensitive   = true
}

variable "pve_insecure" {
  description = "Skip TLS certificate verification. Set true ONLY for homelab nodes with self-signed certificates. Leave null to use the PROXMOX_VE_INSECURE environment variable."
  type        = bool
  default     = null
}

variable "pve_ssh_username" {
  description = "Username used for the provider's SSH connection to the Proxmox node (needed for some clone/disk operations). Usually 'root'."
  type        = string
  default     = "root"
}

# -----------------------------------------------------------------------------
# VM identity & placement
# -----------------------------------------------------------------------------

variable "vm_name" {
  description = "Hostname / display name for the new VM. Must be a valid DNS label (letters, digits, hyphens)."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$", var.vm_name))
    error_message = "vm_name must be a valid hostname: 1-63 chars, letters/digits/hyphens, not starting or ending with a hyphen."
  }
}

variable "node_name" {
  description = "Name of the Proxmox node to create the VM on (as shown in the Proxmox web UI), e.g. 'pve'."
  type        = string
}

variable "template_id" {
  description = "VM ID of the cloud-init-ready template to clone from. The source template MUST have qemu-guest-agent and cloud-init installed."
  type        = number

  validation {
    condition     = var.template_id >= 100 && var.template_id <= 999999999
    error_message = "template_id must be a valid Proxmox VM ID (100-999999999)."
  }
}

variable "vm_id" {
  description = "Explicit VM ID for the new VM. Leave null to let Proxmox assign the next free ID automatically."
  type        = number
  default     = null

  validation {
    condition     = var.vm_id == null || (var.vm_id >= 100 && var.vm_id <= 999999999)
    error_message = "vm_id must be null (auto-assign) or a valid Proxmox VM ID (100-999999999)."
  }
}

# -----------------------------------------------------------------------------
# CPU & memory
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
  description = "Number of CPU sockets."
  type        = number
  default     = 1

  validation {
    condition     = var.sockets >= 1 && var.sockets <= 4
    error_message = "sockets must be between 1 and 4."
  }
}

variable "cpu_type" {
  description = "Emulated CPU type. 'x86-64-v2-AES' is a good portable default; use 'host' to pass through the physical CPU for best performance."
  type        = string
  default     = "x86-64-v2-AES"
}

variable "memory" {
  description = "Dedicated RAM for the VM, in megabytes."
  type        = number
  default     = 2048

  validation {
    condition     = var.memory >= 16
    error_message = "memory must be at least 16 (megabytes)."
  }
}

# -----------------------------------------------------------------------------
# Disk
# -----------------------------------------------------------------------------

variable "disk_size" {
  description = "Disk size in gigabytes. Must be >= the size of the source template's disk (disks can only grow, not shrink)."
  type        = number
  default     = 20

  validation {
    condition     = var.disk_size >= 1
    error_message = "disk_size must be at least 1 (gigabyte)."
  }
}

variable "datastore_id" {
  description = "Proxmox storage where the VM disk (and cloud-init disk) live, e.g. 'local-lvm'."
  type        = string
  default     = "local-lvm"
}

variable "disk_interface" {
  description = "Disk bus/interface and index, e.g. 'scsi0', 'virtio0', 'sata0'."
  type        = string
  default     = "scsi0"

  validation {
    condition     = can(regex("^(scsi|virtio|sata|ide)[0-9]+$", var.disk_interface))
    error_message = "disk_interface must be a bus name followed by an index, e.g. scsi0, virtio0, sata0, ide0."
  }
}

# -----------------------------------------------------------------------------
# Networking
# -----------------------------------------------------------------------------

variable "network_bridge" {
  description = "Proxmox network bridge to attach the VM NIC to, e.g. 'vmbr0'."
  type        = string
  default     = "vmbr0"
}

variable "vlan_id" {
  description = "VLAN tag for the NIC. Leave null for an untagged (native) network."
  type        = number
  default     = null

  validation {
    condition     = var.vlan_id == null || (var.vlan_id >= 1 && var.vlan_id <= 4094)
    error_message = "vlan_id must be null or between 1 and 4094."
  }
}

variable "ipv4_address" {
  description = "Guest IPv4 address. Use 'dhcp' for automatic addressing, or static CIDR notation like '192.0.2.50/24'."
  type        = string
  default     = "dhcp"

  validation {
    condition     = var.ipv4_address == "dhcp" || can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}/([0-9]|[1-2][0-9]|3[0-2])$", var.ipv4_address))
    error_message = "ipv4_address must be 'dhcp' or a CIDR address like 192.0.2.50/24."
  }
}

variable "ipv4_gateway" {
  description = "Default IPv4 gateway for static addressing, e.g. '192.0.2.1'. Leave null when using DHCP."
  type        = string
  default     = null

  validation {
    condition     = var.ipv4_gateway == null || can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}$", var.ipv4_gateway))
    error_message = "ipv4_gateway must be null or a plain IPv4 address like 192.0.2.1."
  }
}

variable "dns_servers" {
  description = "List of DNS server IPs pushed to the guest via cloud-init. Leave empty to inherit from DHCP / the Proxmox node."
  type        = list(string)
  default     = []
}

# -----------------------------------------------------------------------------
# cloud-init guest configuration
# -----------------------------------------------------------------------------

variable "ci_username" {
  description = "Initial Linux user created by cloud-init in the guest."
  type        = string
  default     = "tofu"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_-]*$", var.ci_username))
    error_message = "ci_username must be a valid Linux username (lowercase letters, digits, underscores, hyphens; cannot start with a digit)."
  }
}

variable "ci_ssh_public_keys" {
  description = "List of SSH public keys (full 'ssh-ed25519 AAAA... comment' lines) authorized for the cloud-init user. STRONGLY recommended."
  type        = list(string)
  default     = []
}

variable "ci_password" {
  description = "Optional plaintext password for the cloud-init user. Leave null to allow SSH-key-only login (recommended). Treated as a secret."
  type        = string
  default     = null
  sensitive   = true
}

# -----------------------------------------------------------------------------
# VM lifecycle & metadata
# -----------------------------------------------------------------------------

variable "tags" {
  description = "List of tags applied to the VM in the Proxmox UI, e.g. ['opentofu', 'linux']."
  type        = list(string)
  default     = []
}

variable "agent_enabled" {
  description = "Enable the QEMU guest agent. The source template MUST have qemu-guest-agent installed and running, otherwise apply will hang waiting for an IP."
  type        = bool
  default     = true
}

variable "started" {
  description = "Whether the VM should be powered on after creation."
  type        = bool
  default     = true
}

variable "start_on_boot" {
  description = "Whether the VM should start automatically when the Proxmox node boots."
  type        = bool
  default     = true
}
