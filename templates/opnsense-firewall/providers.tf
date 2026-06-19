# ---------------------------------------------------------------------------
# providers.tf
# ---------------------------------------------------------------------------
# Declares the OpenTofu version, the required provider (browningluke/opnsense),
# and how to authenticate against an OPNsense firewall's REST API.
#
# WHAT YOU CHANGE HERE: nothing, normally. The actual connection details
# (URL, API key, API secret) come from variables that you supply either in
# terraform.tfvars or — preferred for secrets — via environment variables.
# ---------------------------------------------------------------------------

terraform {
  # OpenTofu 1.6 was the first stable release; this allows all 1.x versions.
  required_version = ">= 1.9.0"

  required_providers {
    opnsense = {
      source  = "browningluke/opnsense"
      version = "~> 0.24.0"
    }
  }
}

# ---------------------------------------------------------------------------
# OPNsense provider connection.
#
# Every argument below reads from a variable that DEFAULTS TO null. When an
# argument is null, the provider transparently falls back to the matching
# environment variable. This lets you keep the API key/secret OUT of any file:
#
#   export OPNSENSE_URI="https://opnsense.example.com"
#   export OPNSENSE_API_KEY="..."
#   export OPNSENSE_API_SECRET="..."
#   export OPNSENSE_ALLOW_INSECURE="false"
#
# See README.md for how to create the key/secret in the OPNsense web UI.
# ---------------------------------------------------------------------------
provider "opnsense" {
  uri            = var.opn_uri            # falls back to OPNSENSE_URI
  api_key        = var.opn_api_key        # falls back to OPNSENSE_API_KEY
  api_secret     = var.opn_api_secret     # falls back to OPNSENSE_API_SECRET
  allow_insecure = var.opn_allow_insecure # falls back to OPNSENSE_ALLOW_INSECURE
}
