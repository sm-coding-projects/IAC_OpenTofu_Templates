# ---------------------------------------------------------------------------
# providers.tf
# ---------------------------------------------------------------------------
# Declares the OpenTofu version requirement, the Proxmox provider, and the
# provider connection settings for your Proxmox VE cluster/host.
#
# WHAT YOU CHANGE HERE: nothing, normally. The connection values come from
# variables (see variables.tf) and, for secrets, from environment variables.
# ---------------------------------------------------------------------------

terraform {
  # OpenTofu CLI version. 1.6.0 was the first stable OpenTofu release.
  required_version = ">= 1.9.0"

  required_providers {
    # The bpg/proxmox provider talks to the Proxmox VE API.
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.110.0"
    }
  }
}

# ---------------------------------------------------------------------------
# Proxmox provider connection
# ---------------------------------------------------------------------------
# Authentication is supplied WITHOUT putting secrets in this file:
#   - Each auth variable defaults to null in variables.tf.
#   - When an argument is null, the provider falls back to its matching
#     PROXMOX_VE_* environment variable.
#
# Recommended (most secure) setup is an API token via environment variables:
#   export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
#   export PROXMOX_VE_API_TOKEN="terraform@pve!mytoken=xxxxxxxx-xxxx-..."
#
# Username/password (less preferred) is also supported:
#   export PROXMOX_VE_USERNAME="terraform@pve"
#   export PROXMOX_VE_PASSWORD="your-strong-password"
# ---------------------------------------------------------------------------
provider "proxmox" {
  # API endpoint, e.g. https://pve.example.com:8006/
  # If null, the PROXMOX_VE_ENDPOINT environment variable is used.
  endpoint = var.pve_endpoint

  # API token in the form "user@realm!tokenid=secret".
  # If null, the PROXMOX_VE_API_TOKEN environment variable is used.
  # Prefer this over username/password.
  api_token = var.pve_api_token

  # Username/password fallback. Leave null and use the API token instead
  # unless your setup specifically requires password auth.
  # If null, PROXMOX_VE_USERNAME / PROXMOX_VE_PASSWORD are used.
  username = var.pve_username
  password = var.pve_password

  # Set to true ONLY if your Proxmox host uses a self-signed TLS
  # certificate (common in homelabs). Leave false in production.
  insecure = var.pve_insecure
}
