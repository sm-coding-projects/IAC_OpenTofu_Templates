# variables.tf
# -----------------------------------------------------------------------------
# All inputs for the Proxmox LXC container template. Auth/secret variables
# default to null so they can be provided via PROXMOX_VE_* environment
# variables (see providers.tf and README.md). Everything else has a safe
# homelab default and a validation block to stop common mistakes.
# -----------------------------------------------------------------------------

# ----------------------------- Provider / auth -------------------------------

variable "proxmox_endpoint" {
  description = "Proxmox VE API endpoint URL, e.g. https://pve.example.com:8006/. Leave null to use the PROXMOX_VE_ENDPOINT environment variable."
  type        = string
  default     = null

  validation {
    # When set, must look like an http(s) URL. null is allowed (env fallback).
    condition     = var.proxmox_endpoint == null || can(regex("^https?://", var.proxmox_endpoint))
    error_message = "proxmox_endpoint must start with http:// or https:// (e.g. https://pve.example.com:8006/), or be null to use PROXMOX_VE_ENDPOINT."
  }
}

variable "proxmox_api_token" {
  description = "Proxmox API token in the form user@realm!tokenid=uuid. Leave null to use the PROXMOX_VE_API_TOKEN environment variable (recommended)."
  type        = string
  default     = null
  sensitive   = true

  validation {
    # When set, must contain the realm '!' separator and an '=' before the secret.
    condition     = var.proxmox_api_token == null || can(regex("^[^@]+@[^!]+![^=]+=.+$", var.proxmox_api_token))
    error_message = "proxmox_api_token must look like 'user@realm!tokenid=uuid', or be null to use PROXMOX_VE_API_TOKEN."
  }
}

variable "proxmox_insecure" {
  description = "Skip TLS verification (set true only for self-signed Proxmox certs). Leave null to use the PROXMOX_VE_INSECURE environment variable."
  type        = bool
  default     = null
}

# ------------------------------ Placement ------------------------------------

variable "node_name" {
  description = "Name of the Proxmox node that will host this container (as shown in the Proxmox web UI, e.g. 'pve')."
  type        = string

  validation {
    condition     = length(trimspace(var.node_name)) > 0
    error_message = "node_name must not be empty."
  }
}

variable "vm_id" {
  description = "Numeric container ID (CTID). Leave null to let Proxmox auto-assign the next free ID. Must be >= 100 if set."
  type        = number
  default     = null

  validation {
    condition     = var.vm_id == null || (var.vm_id >= 100 && var.vm_id <= 999999999)
    error_message = "vm_id must be between 100 and 999999999, or null to auto-assign."
  }
}

# ------------------------------- Identity ------------------------------------

variable "hostname" {
  description = "Hostname assigned to the container (also used as its name in Proxmox)."
  type        = string

  validation {
    # RFC 1123 hostname label/dotted form: letters, digits, hyphens, dots.
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(\\.[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$", var.hostname))
    error_message = "hostname must be a valid DNS hostname (letters, digits, hyphens; no spaces or underscores)."
  }
}

variable "description" {
  description = "Free-form description shown in the Proxmox UI for this container."
  type        = string
  default     = "Managed by OpenTofu"
}

variable "tags" {
  description = "List of tags applied to the container in Proxmox (useful for filtering/automation)."
  type        = list(string)
  default     = ["opentofu"]
}

# --------------------------- Operating system --------------------------------

variable "template_file_id" {
  description = "Volume ID of the LXC template tarball, e.g. 'local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst'. The template MUST already be downloaded on the node (see README: pveam)."
  type        = string
  default     = "local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst"

  validation {
    # Form is '<datastore>:vztmpl/<file>'.
    condition     = can(regex("^[^:]+:vztmpl/.+$", var.template_file_id))
    error_message = "template_file_id must look like '<datastore>:vztmpl/<filename>' (e.g. 'local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst')."
  }
}

variable "os_type" {
  description = "Operating-system type of the template. Tells Proxmox which guest tooling/config to apply."
  type        = string
  default     = "debian"

  validation {
    condition     = contains(["alpine", "archlinux", "centos", "debian", "devuan", "fedora", "gentoo", "nixos", "opensuse", "ubuntu", "unmanaged"], var.os_type)
    error_message = "os_type must be one of: alpine, archlinux, centos, debian, devuan, fedora, gentoo, nixos, opensuse, ubuntu, unmanaged."
  }
}

# -------------------------------- Compute ------------------------------------

variable "cores" {
  description = "Number of CPU cores assigned to the container."
  type        = number
  default     = 1

  validation {
    condition     = var.cores >= 1 && var.cores <= 128 && floor(var.cores) == var.cores
    error_message = "cores must be a whole number between 1 and 128."
  }
}

variable "memory" {
  description = "Dedicated RAM for the container, in megabytes (MB)."
  type        = number
  default     = 512

  validation {
    condition     = var.memory >= 16 && var.memory <= 1048576 && floor(var.memory) == var.memory
    error_message = "memory (MB) must be a whole number between 16 and 1048576."
  }
}

variable "swap" {
  description = "Swap space for the container, in megabytes (MB). Set 0 to disable swap."
  type        = number
  default     = 512

  validation {
    condition     = var.swap >= 0 && var.swap <= 1048576 && floor(var.swap) == var.swap
    error_message = "swap (MB) must be a whole number between 0 and 1048576."
  }
}

# --------------------------------- Disk --------------------------------------

variable "disk_size" {
  description = "Root filesystem size in gigabytes (GB)."
  type        = number
  default     = 8

  validation {
    condition     = var.disk_size >= 1 && var.disk_size <= 131072 && floor(var.disk_size) == var.disk_size
    error_message = "disk_size (GB) must be a whole number between 1 and 131072."
  }
}

variable "datastore_id" {
  description = "Proxmox datastore (storage pool) for the container root filesystem, e.g. 'local-lvm'."
  type        = string
  default     = "local-lvm"

  validation {
    condition     = length(trimspace(var.datastore_id)) > 0
    error_message = "datastore_id must not be empty."
  }
}

# ------------------------------- Network -------------------------------------

variable "network_bridge" {
  description = "Proxmox network bridge the container's NIC attaches to, e.g. 'vmbr0'."
  type        = string
  default     = "vmbr0"

  validation {
    condition     = length(trimspace(var.network_bridge)) > 0
    error_message = "network_bridge must not be empty."
  }
}

variable "vlan_id" {
  description = "VLAN tag for the container's NIC. Leave null for an untagged (no VLAN) interface."
  type        = number
  default     = null

  validation {
    condition     = var.vlan_id == null || (var.vlan_id >= 1 && var.vlan_id <= 4094)
    error_message = "vlan_id must be between 1 and 4094, or null for no VLAN tag."
  }
}

variable "ipv4_address" {
  description = "IPv4 configuration for the NIC: either the literal 'dhcp' or a static address in CIDR notation (e.g. 192.0.2.50/24)."
  type        = string
  default     = "dhcp"

  validation {
    # Accept "dhcp" or an IPv4 address with a /0../32 prefix.
    condition     = var.ipv4_address == "dhcp" || can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}/([0-9]|[12][0-9]|3[0-2])$", var.ipv4_address))
    error_message = "ipv4_address must be 'dhcp' or a CIDR address like 192.0.2.50/24."
  }
}

variable "ipv4_gateway" {
  description = "IPv4 default gateway for a static address (e.g. 192.0.2.1). Leave null when using DHCP."
  type        = string
  default     = null

  validation {
    condition     = var.ipv4_gateway == null || can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}$", var.ipv4_gateway))
    error_message = "ipv4_gateway must be a bare IPv4 address like 192.0.2.1, or null."
  }
}

variable "dns_servers" {
  description = "List of DNS server IP addresses for the container. Empty list inherits the Proxmox host's DNS settings."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for s in var.dns_servers : can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}$", s)) || can(regex("^[0-9a-fA-F:]+$", s))])
    error_message = "Each entry in dns_servers must be a valid IPv4 or IPv6 address."
  }
}

# ------------------------------ Credentials ----------------------------------

variable "ssh_public_keys" {
  description = "List of SSH public keys injected into the container's root account. Strongly preferred over a password."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for k in var.ssh_public_keys : can(regex("^(ssh-rsa|ssh-ed25519|ecdsa-sha2-|sk-)", trimspace(k)))])
    error_message = "Each ssh_public_keys entry must be a valid OpenSSH public key (starting with ssh-rsa, ssh-ed25519, ecdsa-sha2-, or sk-)."
  }
}

variable "root_password" {
  description = "Root password for the container. Leave null to disable password login (SSH keys only). If set, must be at least 8 characters."
  type        = string
  default     = null
  sensitive   = true

  validation {
    condition     = var.root_password == null || length(var.root_password) >= 8
    error_message = "root_password must be at least 8 characters, or null to rely on SSH keys."
  }
}

# ------------------------------- Behavior ------------------------------------

variable "unprivileged" {
  description = "Run the container unprivileged (recommended/safer). Set false only if you specifically need a privileged container."
  type        = bool
  default     = true
}

variable "nesting" {
  description = "Enable the 'nesting' feature (required to run Docker/Podman or nested containers inside this LXC)."
  type        = bool
  default     = true
}

variable "start_on_boot" {
  description = "Automatically start the container when the Proxmox host boots."
  type        = bool
  default     = true
}

variable "started" {
  description = "Whether the container should be running after it is created/applied."
  type        = bool
  default     = true
}
