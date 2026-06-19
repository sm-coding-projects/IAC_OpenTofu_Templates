# proxmox-vm

Reusable OpenTofu module that clones a **Proxmox VE** virtual machine from an
existing template and configures CPU, memory, disk, networking and cloud-init.

It uses the [`bpg/proxmox`](https://registry.terraform.io/providers/bpg/proxmox/latest)
provider and a single `proxmox_virtual_environment_vm` resource.

## What it does

- Clones a full (independent) copy of a template VM identified by `template_id`.
- Sets vCPU layout, dedicated memory and a primary disk.
- Attaches one NIC to a bridge, optionally with a VLAN tag.
- Configures cloud-init: IPv4 (DHCP or static), optional DNS servers, a login
  user with SSH keys and an optional password.
- Enables the QEMU guest agent so the guest's IP/MAC addresses are reported back.

## Requirements

- OpenTofu `>= 1.9.0`.
- Provider `bpg/proxmox` `~> 0.110.0` (declared by this module).
- A **cloud-init enabled** template in Proxmox whose `vm_id` you pass as
  `template_id`. For IP/agent reporting the image must include
  `qemu-guest-agent`.

> This module does **not** configure the provider. The **caller (root module)**
> must declare and configure `provider "proxmox"` with the endpoint and
> credentials (typically via the `PROXMOX_VE_ENDPOINT` and
> `PROXMOX_VE_API_TOKEN` environment variables). See the bpg/proxmox docs.

## Usage

```hcl
# Root module: configure the provider once...
provider "proxmox" {
  endpoint = "https://pve.example.com:8006/"
  insecure = true
  # api_token read from PROXMOX_VE_API_TOKEN
}

# ...then call this module per VM.
module "vm" {
  source = "../../modules/proxmox-vm"

  vm_name     = "web-01"
  node_name   = "pve"
  template_id = 9000 # vm_id of your cloud-init template

  cores  = 2
  memory = 4096

  network_bridge = "vmbr0"
  vlan_id        = 20

  # Static address example (omit / use "dhcp" for DHCP):
  ipv4_address = "192.0.2.50/24"
  ipv4_gateway = "192.0.2.1"
  dns_servers  = ["192.0.2.1"]

  username        = "tofu"
  ssh_public_keys = ["ssh-ed25519 AAAA... you@example.com"]

  tags = ["web", "tofu-managed"]
}

output "vm_ip" {
  value = module.vm.ipv4_addresses
}
```

## Inputs

| Name              | Description                                                                 | Type           | Default                | Required |
| ----------------- | --------------------------------------------------------------------------- | -------------- | ---------------------- | :------: |
| `vm_name`         | VM display name.                                                            | `string`       | n/a                    |   yes    |
| `node_name`       | Target Proxmox node, e.g. `pve`.                                            | `string`       | n/a                    |   yes    |
| `template_id`     | vm_id of the source template to clone from.                                | `number`       | n/a                    |   yes    |
| `vm_id`           | Explicit VM id; `null` lets Proxmox assign one.                            | `number`       | `null`                 |    no    |
| `description`     | Description stored on the VM.                                               | `string`       | `"Managed by OpenTofu"`|    no    |
| `tags`            | Tags applied to the VM.                                                     | `list(string)` | `[]`                   |    no    |
| `cores`           | CPU cores per socket (1..128).                                              | `number`       | `2`                    |    no    |
| `sockets`         | CPU sockets (1..4).                                                         | `number`       | `1`                    |    no    |
| `cpu_type`        | Emulated CPU type (`host` for perf, `x86-64-v2-AES` for migration safety). | `string`       | `"x86-64-v2-AES"`      |    no    |
| `memory`          | Dedicated memory in MiB (>= 16).                                            | `number`       | `2048`                 |    no    |
| `disk_size`       | Primary disk size in GiB (>= 1).                                            | `number`       | `20`                   |    no    |
| `datastore_id`    | Datastore for the disk and cloud-init drive.                               | `string`       | `"local-lvm"`          |    no    |
| `disk_interface`  | Disk bus/slot, e.g. `scsi0`.                                                | `string`       | `"scsi0"`              |    no    |
| `network_bridge`  | Bridge for the primary NIC.                                                 | `string`       | `"vmbr0"`              |    no    |
| `vlan_id`         | VLAN tag (1..4094); `null` = untagged.                                     | `number`       | `null`                 |    no    |
| `ipv4_address`    | `"dhcp"` or a static CIDR like `192.0.2.50/24`.                            | `string`       | `"dhcp"`               |    no    |
| `ipv4_gateway`    | IPv4 gateway; required only when `ipv4_address` is static.                 | `string`       | `null`                 |    no    |
| `dns_servers`     | DNS server IPs; empty keeps image/DHCP default.                            | `list(string)` | `[]`                   |    no    |
| `username`        | Cloud-init login user.                                                      | `string`       | `"tofu"`               |    no    |
| `ssh_public_keys` | SSH public keys for the cloud-init user.                                    | `list(string)` | `[]`                   |    no    |
| `vm_password`     | Optional cloud-init password (sensitive); `null` = key-only login.        | `string`       | `null`                 |    no    |
| `agent_enabled`   | Enable the QEMU guest agent.                                                | `bool`         | `true`                 |    no    |
| `started`         | Whether the VM is running after apply.                                      | `bool`         | `true`                 |    no    |
| `start_on_boot`   | Whether the VM auto-starts on node boot.                                    | `bool`         | `true`                 |    no    |

## Outputs

| Name             | Description                                                                                  |
| ---------------- | -------------------------------------------------------------------------------------------- |
| `vm_id`          | The VM id assigned by Proxmox.                                                                |
| `name`           | The VM display name.                                                                          |
| `ipv4_addresses` | IPv4 addresses detected via the guest agent (list of lists). Populated only when the agent reports. |
| `mac_addresses`  | MAC addresses of the VM network interfaces.                                                   |

## Notes

- `ipv4_address` validation accepts only `"dhcp"` or a valid IPv4 CIDR. When set
  to a static CIDR, provide `ipv4_gateway`.
- `vlan_id`, `ipv4_gateway`, `vm_password` and the `dns{}` block are only
  emitted when you actually supply a value, so leaving them at their defaults
  produces a clean DHCP / untagged / key-only configuration.
- `ipv4_addresses` stays empty until the guest agent reports; it requires
  `agent_enabled = true` and `qemu-guest-agent` running in the guest.
