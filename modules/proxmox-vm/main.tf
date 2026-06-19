# =============================================================================
# proxmox-vm module - main.tf
# Clones a Proxmox VE virtual machine from an existing template and configures
# CPU, memory, disk, network and cloud-init. The CALLER (root module) is
# responsible for configuring the bpg/proxmox provider; this module only
# declares which provider it needs.
# =============================================================================

# -----------------------------------------------------------------------------
# Provider requirements.
# A module declares required_providers but MUST NOT contain a provider "..." {}
# config block - the root module that calls this module supplies the endpoint
# and credentials. Do not change these pinned values.
# -----------------------------------------------------------------------------
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.110.0"
    }
  }
}

# -----------------------------------------------------------------------------
# The virtual machine.
# Everything below is driven by the module's input variables (see variables.tf)
# so callers never edit this file - they only pass values.
# -----------------------------------------------------------------------------
resource "proxmox_virtual_environment_vm" "this" {
  # Identity. node_name is the Proxmox host to run on; vm_id may be null so
  # Proxmox auto-assigns the next free id.
  name        = var.vm_name
  node_name   = var.node_name
  vm_id       = var.vm_id
  description = var.description
  tags        = var.tags

  # Power state. started controls whether the VM is running after apply;
  # on_boot makes it auto-start when the Proxmox node powers up.
  started = var.started
  on_boot = var.start_on_boot

  # Guest OS hint. "l26" is the Proxmox identifier for modern Linux 2.6+ kernels
  # and is the right value for virtually all current Linux cloud images.
  operating_system {
    type = "l26"
  }

  # Clone the VM from an existing template (template_id is that template's
  # vm_id). full = true makes an independent full clone rather than a linked
  # clone, which is the safer default for standalone VMs.
  clone {
    vm_id = var.template_id
    full  = true
  }

  # QEMU guest agent. When enabled the agent reports the guest's IP/MAC back to
  # Proxmox (and thus to the ipv4_addresses output). Requires qemu-guest-agent
  # installed inside the template image.
  agent {
    enabled = var.agent_enabled
  }

  # vCPU layout. Total vCPUs = cores * sockets. cpu_type "host" gives the guest
  # the physical CPU's full feature set (fastest) but breaks live migration
  # between dissimilar hosts; "x86-64-v2-AES" is a safe migratable default.
  cpu {
    cores   = var.cores
    sockets = var.sockets
    type    = var.cpu_type
  }

  # Dedicated RAM in MiB.
  memory {
    dedicated = var.memory
  }

  # Primary disk. datastore_id is the Proxmox storage to place the disk on,
  # interface is the bus/slot (e.g. "scsi0"), size is in GiB.
  disk {
    datastore_id = var.datastore_id
    interface    = var.disk_interface
    size         = var.disk_size
  }

  # Primary NIC. vlan_id is only emitted when the caller set one (null = the
  # NIC is untagged / access port on the bridge).
  network_device {
    bridge  = var.network_bridge
    vlan_id = var.vlan_id
  }

  # Cloud-init configuration. This injects network settings, the login user and
  # SSH keys into the guest on first boot. Requires a cloud-init enabled image.
  initialization {
    # Where to store the generated cloud-init disk - reuse the VM's datastore.
    datastore_id = var.datastore_id

    # Network config. For a static address pass a CIDR (e.g. 192.0.2.50/24);
    # the gateway is only included for static addresses (DHCP supplies its own).
    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = var.ipv4_address == "dhcp" ? null : var.ipv4_gateway
      }
    }

    # DNS servers. Only emit the dns{} block when the caller provided servers,
    # otherwise the guest keeps the DNS handed out by DHCP / the image default.
    dynamic "dns" {
      for_each = length(var.dns_servers) > 0 ? [1] : []
      content {
        servers = var.dns_servers
      }
    }

    # Login user provisioned by cloud-init. password is only set when supplied;
    # otherwise key-only login is used (recommended).
    user_account {
      username = var.username
      keys     = var.ssh_public_keys
      password = var.vm_password
    }
  }
}
