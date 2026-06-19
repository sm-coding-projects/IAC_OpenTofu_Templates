# providers.tf
# ---------------------------------------------------------------------------
# Declares the required OpenTofu version, the CiscoDevNet/iosxe provider, and
# configures how OpenTofu talks to your Cisco IOS-XE switch over RESTCONF.
#
# WHAT YOU MUST CHANGE:
#   Nothing in this file directly. The provider reads its settings from the
#   variables defined in variables.tf (set them in terraform.tfvars or via
#   IOSXE_* environment variables). See README.md.
# ---------------------------------------------------------------------------

terraform {
  # OpenTofu 1.6 was the first stable release; this allows all 1.x versions.
  required_version = ">= 1.9.0"

  required_providers {
    # The Cisco IOS-XE provider drives switches/routers via RESTCONF or NETCONF.
    # This template uses RESTCONF (HTTPS), so we point "url" at https://...
    iosxe = {
      source  = "CiscoDevNet/iosxe"
      version = "~> 0.18.0"
    }
  }
}

# ---------------------------------------------------------------------------
# Provider configuration.
#
# Every argument below maps to a variable. Any argument left as null falls back
# to the matching IOSXE_* environment variable (see README.md), so you never
# have to put credentials in a file.
# ---------------------------------------------------------------------------
provider "iosxe" {
  # Base URL of the switch's RESTCONF endpoint, e.g. https://switch.example.com
  # NOTE: "url" is deprecated upstream in favour of "host", but it still works
  # in v0.18.0 and selects RESTCONF automatically. See README.md for details.
  url = var.iosxe_url

  # Force the RESTCONF transport. The provider otherwise defaults to NETCONF;
  # this template is RESTCONF-based, so we set it explicitly.
  protocol = "restconf"

  # Login credentials for the switch (a local IOS-XE user with privilege 15).
  username = var.iosxe_username
  password = var.iosxe_password

  # Set to true to skip TLS certificate verification. Useful for the default
  # self-signed certificate on a fresh switch; prefer a valid cert in production.
  insecure = var.iosxe_insecure
}
