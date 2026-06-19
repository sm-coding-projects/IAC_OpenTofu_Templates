# =============================================================================
# main.tf
# -----------------------------------------------------------------------------
# Clones a single cloud-init Linux VM from an existing Proxmox template.
#
# PREREQUISITE: the source template (var.template_id) must already exist on the
# target node and MUST have BOTH of these installed inside the guest image:
#   - qemu-guest-agent   (so Proxmox/this provider can read the guest IP)
#   - cloud-init         (so the user_account / ip_config below are applied)
# Without qemu-guest-agent, apply can hang waiting for an IP address (see the
# "guest agent timeout" note in README.md).
# =============================================================================

resource "proxmox_virtual_environment_vm" "this" {
  # ----- Identity & placement ------------------------------------------------
  name      = var.vm_name   # VM name shown in the Proxmox UI
  node_name = var.node_name # which Proxmox node hosts this VM
  vm_id     = var.vm_id     # null => Proxmox picks the next free ID
  tags      = var.tags      # free-form labels in the UI

  # ----- Power / boot behaviour ----------------------------------------------
  started = var.started       # power on after creation?
  on_boot = var.start_on_boot # auto-start when the node boots?

  # ----- Guest OS hint -------------------------------------------------------
  # "l26" = Linux 2.6+/modern kernel. Change only if cloning a non-Linux image.
  operating_system {
    type = "l26"
  }

  # ----- Clone source --------------------------------------------------------
  # Performs a FULL clone (independent copy) of the template disk.
  clone {
    vm_id = var.template_id # source template's VM ID
    full  = true            # full clone, not a linked clone
  }

  # ----- QEMU guest agent ----------------------------------------------------
  # When enabled, the provider waits for the agent to report an IP. The source
  # template must have qemu-guest-agent installed and enabled.
  agent {
    enabled = var.agent_enabled
  }

  # ----- CPU -----------------------------------------------------------------
  cpu {
    cores   = var.cores
    sockets = var.sockets
    type    = var.cpu_type
  }

  # ----- Memory --------------------------------------------------------------
  memory {
    dedicated = var.memory # in megabytes
  }

  # ----- Primary disk --------------------------------------------------------
  # The clone copies the template's disk; `size` can grow it (never shrink).
  disk {
    datastore_id = var.datastore_id
    interface    = var.disk_interface
    size         = var.disk_size
  }

  # ----- Network interface ---------------------------------------------------
  # vlan_id is only emitted when set, so leaving var.vlan_id = null produces an
  # untagged NIC instead of "vlan_id = null".
  network_device {
    bridge  = var.network_bridge
    vlan_id = var.vlan_id
  }

  # ----- cloud-init ----------------------------------------------------------
  # Generates a cloud-init drive on the same datastore and feeds it network +
  # user settings on first boot.
  initialization {
    datastore_id = var.datastore_id

    # IP configuration. For static addressing, ipv4_address is a CIDR and
    # ipv4_gateway is set; for DHCP, ipv4_address = "dhcp" and gateway is null.
    ip_config {
      ipv4 {
        address = var.ipv4_address
        # Only send a gateway for static configs. DHCP must NOT have one.
        gateway = var.ipv4_address == "dhcp" ? null : var.ipv4_gateway
      }
    }

    # DNS block is only rendered when the user supplies dns_servers, otherwise
    # the guest inherits DNS from DHCP / the node.
    dynamic "dns" {
      for_each = length(var.dns_servers) > 0 ? [1] : []
      content {
        servers = var.dns_servers
      }
    }

    # Initial user. SSH keys are strongly preferred over a password.
    # password is null by default (key-only login).
    user_account {
      username = var.ci_username
      keys     = var.ci_ssh_public_keys
      password = var.ci_password
    }
  }
}
