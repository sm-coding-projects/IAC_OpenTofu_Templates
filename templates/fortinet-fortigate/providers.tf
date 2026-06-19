# ---------------------------------------------------------------------------
# providers.tf
# ---------------------------------------------------------------------------
# Declares the OpenTofu version requirement, the FortiOS provider, and how to
# authenticate against a FortiGate (NGFW) over its REST API.
#
# WHAT YOU CHANGE HERE: nothing, normally. The connection details (hostname,
# REST API token, VDOM) come from variables (see variables.tf) and — preferred
# for the secret token — from environment variables. See README.md.
# ---------------------------------------------------------------------------

terraform {
  # OpenTofu CLI version. 1.6.0 was the first stable OpenTofu release; this
  # allows 1.9.0 and newer.
  required_version = ">= 1.9.0"

  required_providers {
    # The fortinetdev/fortios provider talks to the FortiGate REST API.
    # Pinned to the 1.24.x series (latest verified: 1.24.1).
    fortios = {
      source  = "fortinetdev/fortios"
      version = "~> 1.24"
    }
  }
}

# ---------------------------------------------------------------------------
# FortiOS provider connection
# ---------------------------------------------------------------------------
# Authentication is supplied WITHOUT putting the token in this file:
#   - Each auth variable defaults to null in variables.tf.
#   - When an argument is null, the provider falls back to its matching
#     FORTIOS_* environment variable.
#
# Recommended (most secure) setup — export the token via the environment:
#   export FORTIOS_ACCESS_HOSTNAME="fw01.example.com"   # host or IP (no scheme)
#   export FORTIOS_ACCESS_TOKEN="your-rest-api-token"   # SECRET — keep out of files
#   export FORTIOS_INSECURE="false"                     # true only for self-signed labs
#   # Optional CA bundle for a private CA: export FORTIOS_CA_CABUNDLE="/path/ca.pem"
#   # (or set cabundlefile in the provider block; use FORTIOS_CA_CACERT / cacert for a single CA cert)
#
# The REST API token is created in the FortiGate GUI under
# System > Administrators > Create New > REST API Admin. See README.md for the
# full procedure (trusted-host source IP, scoped admin profile, etc.).
# ---------------------------------------------------------------------------
provider "fortios" {
  # FortiGate management host or IP (no https:// scheme).
  # If null, the FORTIOS_ACCESS_HOSTNAME environment variable is used.
  hostname = var.fortios_hostname

  # REST API access token. SENSITIVE — never commit a real token.
  # If null, the FORTIOS_ACCESS_TOKEN environment variable is used (preferred).
  token = var.fortios_token

  # Skip TLS certificate verification. LAST-RESORT setting for a FortiGate that
  # still uses its factory self-signed certificate. Prefer a trusted cert (or a
  # CA bundle via FORTIOS_CA_CABUNDLE / the cabundlefile argument, or a single CA
  # cert via FORTIOS_CA_CACERT / cacert) and keep this false in production.
  # If null, the FORTIOS_INSECURE environment variable is used.
  insecure = var.fortios_insecure

  # Virtual Domain (VDOM) to manage. On a single-VDOM FortiGate this is the
  # default VDOM "root". On a multi-VDOM device, set this to the target VDOM.
  vdom = var.fortios_vdom
}
