# providers.tf
#
# This is the ROOT module of the example. The root caller is always
# responsible for configuring providers; the reusable module under
# ../../modules/proxmox-vm only DECLARES which provider it needs, it does
# NOT configure one. That is why the provider "proxmox" {} block lives here
# and not in the module.

terraform {
  # OpenTofu 1.6 was the first stable release; allow any 1.x.
  required_version = ">= 1.9.0"

  required_providers {
    # bpg/proxmox is the actively maintained Proxmox VE provider.
    # The module declares the SAME source + version; keeping them in sync
    # avoids "provider version mismatch" errors during `tofu init`.
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.110.0"
    }
  }
}

# Provider configuration (ROOT responsibility).
#
# All three auth-related variables default to null. When an argument is null,
# the provider transparently falls back to its environment variable:
#   endpoint  -> PROXMOX_VE_ENDPOINT
#   api_token -> PROXMOX_VE_API_TOKEN
#   insecure  -> PROXMOX_VE_INSECURE
# This lets you keep secrets OUT of tfvars files by exporting env vars instead.
provider "proxmox" {
  endpoint  = var.pve_endpoint  # e.g. https://pve.example.com:8006/
  api_token = var.pve_api_token # "user@realm!tokenid=uuid" — keep this secret
  insecure  = var.pve_insecure  # true only for self-signed PVE certs (homelab)
}
