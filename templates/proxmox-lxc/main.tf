# main.tf
# -----------------------------------------------------------------------------
# Creates a single Proxmox LXC container from a pre-downloaded OS template.
#
# IMPORTANT PRE-REQUISITE:
#   The LXC template referenced by var.template_file_id must ALREADY exist on
#   the target node. Download one first on the Proxmox host, e.g.:
#       pveam update
#       pveam available --section system | grep debian-12
#       pveam download local debian-12-standard_12.7-1_amd64.tar.zst
#   This template only references that file; it does not download it for you.
# -----------------------------------------------------------------------------

resource "proxmox_virtual_environment_container" "this" {
  # --- Placement & identity ---------------------------------------------------
  node_name = var.node_name # Proxmox node that hosts the container.
  vm_id     = var.vm_id     # null => Proxmox auto-assigns the next free CTID.

  description = var.description
  tags        = var.tags

  # --- Lifecycle / behavior ---------------------------------------------------
  unprivileged  = var.unprivileged  # true is the safer default.
  started       = var.started       # Whether to power on after apply.
  start_on_boot = var.start_on_boot # Auto-start with the Proxmox host.

  # --- Container features ------------------------------------------------------
  # 'nesting' lets you run Docker/Podman or nested containers inside this LXC.
  features {
    nesting = var.nesting
  }

  # --- CPU --------------------------------------------------------------------
  cpu {
    cores = var.cores
  }

  # --- Memory -----------------------------------------------------------------
  memory {
    dedicated = var.memory # RAM in MB.
    swap      = var.swap   # Swap in MB (0 disables swap).
  }

  # --- Root filesystem --------------------------------------------------------
  disk {
    datastore_id = var.datastore_id # Storage pool, e.g. local-lvm.
    size         = var.disk_size    # Size in GB.
  }

  # --- Operating system -------------------------------------------------------
  # template_file_id points at the LXC template tarball already on the node.
  operating_system {
    template_file_id = var.template_file_id
    type             = var.os_type
  }

  # --- Network interface ------------------------------------------------------
  # vlan_id is passed through as-is: null means an untagged interface.
  network_interface {
    name     = "veth0" # Interface name inside Proxmox.
    bridge   = var.network_bridge
    vlan_id  = var.vlan_id
    firewall = false # Set true to enable the Proxmox firewall on this NIC.
  }

  # --- Guest initialization (hostname, DNS, IP, credentials) ------------------
  initialization {
    hostname = var.hostname

    # DNS block is only emitted when at least one server is supplied; otherwise
    # the container inherits the host's DNS configuration.
    dynamic "dns" {
      for_each = length(var.dns_servers) > 0 ? [1] : []
      content {
        servers = var.dns_servers
      }
    }

    # IPv4 configuration for the NIC above.
    #   - "dhcp"        => address = "dhcp", no gateway.
    #   - static (CIDR) => address = "<ip>/<prefix>", gateway = var.ipv4_gateway.
    ip_config {
      ipv4 {
        address = var.ipv4_address
        # Only set a gateway for a static address; null is fine for DHCP.
        gateway = var.ipv4_address == "dhcp" ? null : var.ipv4_gateway
      }
    }

    # Root credentials. keys/password are optional; supplying at least one
    # (SSH keys recommended) lets you log in to the container.
    user_account {
      keys     = var.ssh_public_keys
      password = var.root_password
    }
  }
}
