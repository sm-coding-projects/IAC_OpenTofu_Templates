# ---------------------------------------------------------------------------
# providers.tf
# ---------------------------------------------------------------------------
# Declares the OpenTofu version, the required provider
# (PaloAltoNetworks/panos v2), and how to authenticate against a PAN-OS NGFW.
#
# WHAT YOU CHANGE HERE: nothing, normally. The actual connection details
# (hostname, API key OR username/password) come from variables that you supply
# either in terraform.tfvars or — preferred for secrets — via environment
# variables. See README.md for how to mint a PAN-OS API key.
#
# IMPORTANT — v2, NOT v1: the v2.x panos provider is a PLUGIN-FRAMEWORK provider.
# Resources use NESTED ATTRIBUTE syntax with "=" (e.g. location = { vsys = {
# name = "vsys1" } } and rules = [ { ... } ]) — NOT the legacy block syntax used
# by the v1.x provider. Pinning to "~> 2.0" keeps you on v2.x.
# ---------------------------------------------------------------------------

terraform {
  # OpenTofu 1.9+. (The panos v2 provider itself requires Terraform 1.8+.)
  required_version = ">= 1.9.0"

  required_providers {
    panos = {
      source  = "PaloAltoNetworks/panos"
      version = "~> 2.0"
    }
  }
}

# ---------------------------------------------------------------------------
# PAN-OS provider connection.
#
# Every credential argument below reads from a variable that DEFAULTS TO null.
# When an argument is null, the provider transparently falls back to the
# matching environment variable. This keeps the API key / password OUT of any
# file. Two auth methods are supported (highest priority first):
#
#   PREFERRED — API key:
#     export PANOS_HOSTNAME="fw01.example.com"
#     export PANOS_API_KEY="LUFRPT...=="
#
#   ALTERNATIVE — username/password (used only if no api_key is set):
#     export PANOS_HOSTNAME="fw01.example.com"
#     export PANOS_USERNAME="tofu-api"
#     export PANOS_PASSWORD="..."
#
# Optional connection tuning (all have env-var fallbacks too):
#   PANOS_PORT, PANOS_PROTOCOL (https|http), PANOS_SKIP_VERIFY_CERTIFICATE,
#   PANOS_TARGET (NGFW serial when proxying through Panorama).
#
# This same provider block also works against PANORAMA — just point hostname at
# the Panorama appliance. Resources then use a device_group / template location
# instead of a vsys location (see comments in main.tf and the shared guide).
# ---------------------------------------------------------------------------
provider "panos" {
  hostname = var.panos_hostname # falls back to PANOS_HOSTNAME

  # --- API key auth (preferred). Null => falls back to PANOS_API_KEY. ---
  api_key = var.panos_api_key

  # --- Username/password auth (alternative). Used only when api_key is unset.
  #     Null => fall back to PANOS_USERNAME / PANOS_PASSWORD. ---
  username = var.panos_username
  password = var.panos_password

  # Skip TLS verification. Leave null to use PANOS_SKIP_VERIFY_CERTIFICATE.
  # Enable ONLY for a lab firewall using a self-signed certificate. Keep
  # verification ON (false/unset) in production with a trusted certificate.
  skip_verify_certificate = var.panos_skip_verify_certificate
}
