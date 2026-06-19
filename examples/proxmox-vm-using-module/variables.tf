# variables.tf
#
# Inputs for the example root module. These fall into two groups:
#   1. Provider auth (endpoint / token / insecure) — consumed by providers.tf.
#   2. Shared + per-VM settings — passed into the proxmox-vm module in main.tf.

# ---------------------------------------------------------------------------
# Provider authentication
# ---------------------------------------------------------------------------

variable "pve_endpoint" {
  description = "Proxmox VE API endpoint URL, including scheme and port, with a trailing slash (e.g. https://pve.example.com:8006/). Leave null to use the PROXMOX_VE_ENDPOINT environment variable."
  type        = string
  default     = null

  validation {
    # Allow null (env-var fallback) OR a proper http(s) URL.
    condition     = var.pve_endpoint == null || can(regex("^https?://", var.pve_endpoint))
    error_message = "pve_endpoint must be null or start with http:// or https:// (e.g. https://pve.example.com:8006/)."
  }
}

variable "pve_api_token" {
  description = "Proxmox VE API token in the form 'user@realm!tokenid=uuid'. Leave null to use the PROXMOX_VE_API_TOKEN environment variable. NEVER commit a real token."
  type        = string
  default     = null
  sensitive   = true

  validation {
    # Allow null (env-var fallback) OR the 'user@realm!tokenid=secret' shape.
    condition     = var.pve_api_token == null || can(regex("^[^@]+@[^!]+![^=]+=.+$", var.pve_api_token))
    error_message = "pve_api_token must be null or look like 'user@realm!tokenid=uuid'."
  }
}

variable "pve_insecure" {
  description = "Skip TLS certificate verification. Set true only for self-signed Proxmox certificates (common in homelabs). Leave null to use the PROXMOX_VE_INSECURE environment variable."
  type        = bool
  default     = null
}

# ---------------------------------------------------------------------------
# Shared VM settings — applied to EVERY VM created by the module
# ---------------------------------------------------------------------------

variable "node_name" {
  description = "Target Proxmox node that will host the VMs, e.g. \"pve\"."
  type        = string

  validation {
    condition     = length(var.node_name) > 0
    error_message = "node_name must not be empty."
  }
}

variable "template_id" {
  description = "vm_id of the source template (a cloud-init-ready VM template) to CLONE from. Every VM in this example is a clone of this template."
  type        = number

  validation {
    condition     = var.template_id >= 100 && var.template_id <= 999999999
    error_message = "template_id must be a valid Proxmox VM id (100 or higher)."
  }
}

variable "ssh_public_keys" {
  description = "List of SSH public keys injected into every VM via cloud-init so you can log in immediately after boot. Each entry is a full public key string (e.g. \"ssh-ed25519 AAAA... user@host\")."
  type        = list(string)
  default     = []

  validation {
    # Each non-empty entry should look like an OpenSSH public key.
    condition     = alltrue([for k in var.ssh_public_keys : can(regex("^(ssh-(rsa|ed25519)|ecdsa-)", k))])
    error_message = "Each ssh_public_keys entry must be an OpenSSH public key starting with ssh-rsa, ssh-ed25519, or ecdsa-."
  }
}

# ---------------------------------------------------------------------------
# Per-VM settings — a map of VM name => overrides.
#
# This is the heart of the "reuse a module" pattern: main.tf iterates this map
# with for_each and calls the module once per entry. Every field is optional()
# with a sensible default that mirrors the module defaults, so a minimal entry
# like { } is valid and produces a 2-core / 2 GiB / DHCP VM.
# ---------------------------------------------------------------------------

variable "vms" {
  description = "Map of VM instances to create. The map KEY is used as the VM name (and instance key). Each value overrides per-VM settings; omit any field to inherit the module default."
  type = map(object({
    # CPU / memory sizing.
    cores  = optional(number, 2)
    memory = optional(number, 2048) # MiB

    # Storage.
    disk_size = optional(number, 20) # GiB

    # Networking. "dhcp" or a static CIDR like 192.0.2.50/24.
    ipv4_address = optional(string, "dhcp")
    ipv4_gateway = optional(string) # required only for static IPs
    vlan_id      = optional(number) # null = untagged
    tags         = optional(list(string), [])

    # Lifecycle.
    started = optional(bool, true)
  }))
  default = {}

  validation {
    # cores per VM: module enforces 1..128; validate early for a clearer error.
    condition     = alltrue([for v in var.vms : v.cores >= 1 && v.cores <= 128])
    error_message = "Each VM's cores must be between 1 and 128."
  }

  validation {
    # memory per VM: module requires >= 16 MiB.
    condition     = alltrue([for v in var.vms : v.memory >= 16])
    error_message = "Each VM's memory must be at least 16 (MiB)."
  }

  validation {
    # ipv4_address must be "dhcp" or a valid IPv4 CIDR.
    condition = alltrue([
      for v in var.vms :
      v.ipv4_address == "dhcp" || can(cidrhost(v.ipv4_address, 0))
    ])
    error_message = "Each VM's ipv4_address must be \"dhcp\" or a valid IPv4 CIDR like 192.0.2.50/24."
  }

  validation {
    # A static IP needs a gateway; DHCP must not require one.
    condition = alltrue([
      for v in var.vms :
      v.ipv4_address == "dhcp" || v.ipv4_gateway != null
    ])
    error_message = "Any VM with a static ipv4_address must also set ipv4_gateway."
  }
}
