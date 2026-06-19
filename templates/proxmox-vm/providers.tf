# =============================================================================
# providers.tf
# -----------------------------------------------------------------------------
# Declares the OpenTofu / provider version requirements and configures the
# bpg/proxmox provider so it can talk to your Proxmox VE API.
#
# WHAT YOU CHANGE: nothing in this file directly. All connection details are
# supplied through variables (see variables.tf) or environment variables.
# =============================================================================

terraform {
  # OpenTofu 1.6 was the first stable release; this allows any 1.x version.
  required_version = ">= 1.9.0"

  required_providers {
    # The bpg/proxmox provider drives the Proxmox VE REST API.
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.110.0"
    }
  }
}

# -----------------------------------------------------------------------------
# Proxmox provider connection.
#
# Each argument below falls back to its matching environment variable when the
# variable is left null (the recommended way to pass secrets). Specifically:
#   endpoint   -> PROXMOX_VE_ENDPOINT
#   api_token  -> PROXMOX_VE_API_TOKEN
#   insecure   -> PROXMOX_VE_INSECURE
# See the README for how to export these.
# -----------------------------------------------------------------------------
provider "proxmox" {
  # Base URL of your Proxmox API, e.g. https://pve.example.com:8006/
  endpoint = var.pve_endpoint

  # API token in the form "user@realm!tokenid=uuid". Treated as a secret.
  api_token = var.pve_api_token

  # Set to true ONLY for homelab nodes using self-signed TLS certificates.
  insecure = var.pve_insecure

  # The bpg/proxmox provider needs an SSH connection to the node for a few
  # operations (e.g. importing/resizing disks during a clone). It authenticates
  # with your local SSH agent. Make sure `ssh-add -l` lists a key that can log
  # in to the Proxmox node as `pve_ssh_username`.
  ssh {
    agent    = true
    username = var.pve_ssh_username
  }
}
