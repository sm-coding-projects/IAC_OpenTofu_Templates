# providers.tf
# -----------------------------------------------------------------------------
# Declares the OpenTofu version + the terraform-routeros provider, and configures
# how OpenTofu talks to your MikroTik switch over the RouterOS REST API.
#
# WHAT YOU CHANGE: nothing here, normally. Supply credentials via variables
# (terraform.tfvars) or — preferably — via the ROS_* environment variables
# documented in the README and terraform.tfvars.example.
# -----------------------------------------------------------------------------

terraform {
  # OpenTofu 1.6 was the first stable release; this allows any 1.x.
  required_version = ">= 1.9.0"

  required_providers {
    # The community RouterOS provider. Source + version are pinned so that
    # `tofu init` always pulls a known-good, schema-compatible release.
    routeros = {
      source  = "terraform-routeros/routeros"
      version = "~> 1.99"
    }
  }
}

# -----------------------------------------------------------------------------
# Provider configuration.
#
# Each argument below defaults to a variable that itself defaults to null.
# When an argument is null, the RouterOS provider transparently falls back to
# its matching environment variable (ROS_HOSTURL / ROS_USERNAME / ROS_PASSWORD /
# ROS_INSECURE). This lets you keep secrets OUT of your .tf and .tfvars files:
# just `export ROS_PASSWORD=...` before running tofu.
# -----------------------------------------------------------------------------
provider "routeros" {
  hosturl  = var.ros_hosturl  # e.g. "https://192.0.2.1" — falls back to $ROS_HOSTURL
  username = var.ros_username # e.g. "admin"             — falls back to $ROS_USERNAME
  password = var.ros_password # secret                    — falls back to $ROS_PASSWORD
  insecure = var.ros_insecure # true to skip TLS verify   — falls back to $ROS_INSECURE
}
