# ---------------------------------------------------------------------------
# providers.tf
# ---------------------------------------------------------------------------
# Declares the OpenTofu version requirement, the Cisco FMC provider, and the
# provider connection settings for your Firepower Management Center (FMC),
# cloud-delivered FMC (cdFMC), or Security Cloud Control (SCC).
#
# "Firepower as code" means managing Firepower Threat Defense (FTD) devices
# THROUGH an FMC/cdFMC/SCC. You do NOT talk to the FTD directly; you create
# objects, policies, and rules on the manager, then DEPLOY them to the FTD.
#
# WHAT YOU CHANGE HERE: nothing, normally. The connection values come from
# variables (see variables.tf) and, for secrets, from environment variables.
# ---------------------------------------------------------------------------

terraform {
  # OpenTofu CLI version requirement.
  required_version = ">= 1.9.0"

  required_providers {
    # The CiscoDevNet/fmc provider talks to the FMC/cdFMC REST API.
    # This template targets the v2.x (plugin-framework) provider, which uses
    # NESTED ATTRIBUTE syntax (e.g. items = [{ ... }]), NOT legacy blocks.
    fmc = {
      source  = "CiscoDevNet/fmc"
      version = "~> 2.4"
    }
  }
}

# ---------------------------------------------------------------------------
# FMC provider connection
# ---------------------------------------------------------------------------
# Authentication is supplied WITHOUT putting secrets in this file:
#   - Each auth variable defaults to null in variables.tf.
#   - When an argument is null, the provider falls back to its matching
#     FMC_* environment variable.
#
# The provider auto-detects which kind of manager you are talking to:
#
#   SELF-HOSTED FMC  ->  url + username + password
#     export FMC_URL="https://fmc.example.com"
#     export FMC_USERNAME="apiuser"
#     export FMC_PASSWORD="your-strong-password"
#
#   cdFMC / SCC      ->  url + token   (an API/access token, no username)
#     export FMC_URL="https://your-tenant.app.us.cdo.cisco.com"
#     export FMC_TOKEN="your-cdfmc-or-scc-api-token"
#
# Use ONE of the two auth styles. Do not set username/password AND token.
# ---------------------------------------------------------------------------
provider "fmc" {
  # Base URL of the FMC / cdFMC / SCC, e.g. https://fmc.example.com
  # If null, the FMC_URL environment variable is used.
  url = var.fmc_url

  # --- Self-hosted FMC: username + password ---
  # If null, FMC_USERNAME / FMC_PASSWORD are used.
  username = var.fmc_username
  password = var.fmc_password

  # --- cdFMC / SCC: token ---
  # If null, FMC_TOKEN is used. Leave username/password null when using a token.
  token = var.fmc_token

  # TLS certificate verification.
  # IMPORTANT: this provider DEFAULTS to insecure = true (it SKIPS TLS
  # verification). For production you should set this to FALSE and present a
  # proper CA-trusted certificate on the FMC. Drive it from a variable so you
  # can flip it per environment. If var.fmc_insecure is null, the FMC_INSECURE
  # environment variable is used.
  insecure = var.fmc_insecure

  # How long the provider waits on a single API request (e.g. "60s").
  # If null, FMC_REQTIMEOUT is used. Long deploys may need a higher value.
  req_timeout = var.fmc_req_timeout

  # How many times the provider retries a failed API call.
  # If null, FMC_RETRIES is used (provider default is 3).
  retries = var.fmc_retries
}
