# providers.tf
# -----------------------------------------------------------------------------
# Declares the OpenTofu CLI version, the Proxmox provider (pinned), and the
# provider connection settings. A newcomer normally does NOT need to edit this
# file: the connection values are pulled from variables, which in turn default
# to null so they can be supplied safely via environment variables.
# -----------------------------------------------------------------------------

terraform {
  # OpenTofu 1.6 was the first stable release; ">= 1.6.0" allows all 1.x.
  required_version = ">= 1.9.0"

  required_providers {
    # bpg/proxmox is the actively maintained Proxmox VE provider.
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.110.0"
    }
  }
}

# -----------------------------------------------------------------------------
# Proxmox provider connection.
#
# Every argument below reads from a variable that DEFAULTS TO null. When an
# argument is null, the provider transparently falls back to its matching
# environment variable. That lets you keep secrets out of .tf / .tfvars files:
#
#   export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
#   export PROXMOX_VE_API_TOKEN="terraform@pve!mytoken=xxxxxxxx-...."
#   export PROXMOX_VE_INSECURE="true"   # only if using a self-signed cert
#
# You may instead set these in terraform.tfvars, but the API token is a SECRET,
# so the environment-variable approach is strongly recommended.
# -----------------------------------------------------------------------------
provider "proxmox" {
  # Base URL of the Proxmox VE API, e.g. https://pve.example.com:8006/
  # Falls back to PROXMOX_VE_ENDPOINT when var.proxmox_endpoint is null.
  endpoint = var.proxmox_endpoint

  # API token in the form: user@realm!tokenid=uuid
  # Falls back to PROXMOX_VE_API_TOKEN when var.proxmox_api_token is null.
  api_token = var.proxmox_api_token

  # Set to true ONLY if your Proxmox node uses a self-signed TLS certificate.
  # Falls back to PROXMOX_VE_INSECURE when var.proxmox_insecure is null.
  insecure = var.proxmox_insecure
}
