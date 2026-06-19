# providers.tf
# Declares the required OpenTofu version, the RouterOS provider (pinned), and
# the provider connection settings. A NEW user normally does NOT edit this file
# directly: the connection values come from variables (see variables.tf), and the
# credentials should be supplied via ROS_* environment variables (see README.md).

terraform {
  # OpenTofu 1.6 was the first stable release; this allows any 1.x.
  required_version = ">= 1.9.0"

  required_providers {
    routeros = {
      source  = "terraform-routeros/routeros"
      version = "~> 1.99"
    }
  }
}

# RouterOS provider connection.
# All four credential/connection values are wired to variables. Because the auth
# variables default to null, leaving them unset lets the provider fall back to the
# matching environment variable (ROS_HOSTURL / ROS_USERNAME / ROS_PASSWORD /
# ROS_INSECURE). That is the recommended way to pass secrets - keep them out of
# .tfvars and out of version control.
provider "routeros" {
  hosturl  = var.ros_hosturl  # e.g. https://192.0.2.1 - falls back to ROS_HOSTURL
  username = var.ros_username # falls back to ROS_USERNAME
  password = var.ros_password # SENSITIVE - falls back to ROS_PASSWORD
  insecure = var.ros_insecure # true accepts self-signed certs - falls back to ROS_INSECURE

  # Optional: PEM CA certificate (path or inline) used to verify the router's
  # TLS certificate. Leave null to skip; only meaningful when insecure = false.
  ca_certificate = var.ros_ca_certificate
}
