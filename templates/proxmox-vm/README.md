# Proxmox cloud-init Linux VM (standalone template)

Clone a single cloud-init-ready Linux VM from an existing Proxmox VE template
using OpenTofu and the [`bpg/proxmox`](https://registry.terraform.io/providers/bpg/proxmox/latest)
provider. This template is **self-contained** — copy the directory, fill in a
few values, and `tofu apply`.

---

## What you get

- One `proxmox_virtual_environment_vm` created as a **full clone** of your
  template.
- CPU, memory, disk size, network bridge/VLAN, and cloud-init (user, SSH keys,
  IP config, DNS) all driven by simple variables.
- Outputs with the new VM's ID, name, MAC address(es), and guest IP address(es).

---

## Prerequisites

1. **OpenTofu >= 1.9.0** installed (`tofu version`).
2. **A Proxmox VE node** you can reach over HTTPS.
3. **A cloud-init-ready template VM** already on that node. The template's guest
   image **must** have both of these installed:
   - `qemu-guest-agent` — so Proxmox can report the VM's IP back to OpenTofu.
   - `cloud-init` — so the username/SSH keys/IP settings are actually applied.

   Most distro "cloud images" (Ubuntu, Debian, Rocky, etc.) already include
   cloud-init; you typically just need to install `qemu-guest-agent` and
   convert the VM to a template. Note its **VM ID** — that is your `template_id`.
4. **A Proxmox API token** with permission to clone and manage VMs. In the
   Proxmox UI: *Datacenter → Permissions → API Tokens → Add*. Create (or reuse)
   a role with at least `VM.Allocate`, `VM.Clone`, `VM.Config.*`,
   `VM.PowerMgmt`, `Datastore.AllocateSpace`, and `Datastore.Audit`, then grant
   it on `/`. The token string looks like `user@realm!tokenid=<uuid>`.
5. **SSH access to the node** via your SSH agent. The provider opens an SSH
   connection (as `pve_ssh_username`, default `root`) for some clone/disk
   operations. Confirm `ssh-add -l` lists a key that can log in to the node.

---

## Quick start

```sh
# 1. Copy this template directory somewhere and enter it, then:
cp terraform.tfvars.example terraform.tfvars

# 2. Edit terraform.tfvars: set vm_name, node_name, template_id, your SSH key, etc.
$EDITOR terraform.tfvars

# 3. Supply your Proxmox credentials as environment variables (recommended):
export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
export PROXMOX_VE_API_TOKEN="user@pam!mytoken=00000000-0000-0000-0000-000000000000"
# For a homelab node with a self-signed cert, also:
# export PROXMOX_VE_INSECURE=true

# 4. Initialise, review the plan, and create the VM:
tofu init
tofu plan
tofu apply

# 5. When you are finished, tear it down:
tofu destroy
```

---

## Supplying secrets via environment variables

The auth variables default to `null`, which lets the provider fall back to its
environment variables. This keeps secrets out of `terraform.tfvars` and your
state files on disk:

| Variable / provider arg | Environment variable   | Example                                   |
| ----------------------- | ---------------------- | ----------------------------------------- |
| `pve_endpoint`          | `PROXMOX_VE_ENDPOINT`  | `https://pve.example.com:8006/`           |
| `pve_api_token`         | `PROXMOX_VE_API_TOKEN` | `user@pam!id=<uuid>`                       |
| `pve_insecure`          | `PROXMOX_VE_INSECURE`  | `true` (self-signed homelab certs only)   |

If you prefer, you can instead set `pve_endpoint` / `pve_api_token` in
`terraform.tfvars` — but never commit that file.

---

## Variables

| Name                 | Type           | Default            | Description                                                                 |
| -------------------- | -------------- | ------------------ | --------------------------------------------------------------------------- |
| `pve_endpoint`       | `string`       | `null`             | API URL. Falls back to `PROXMOX_VE_ENDPOINT`.                               |
| `pve_api_token`      | `string`       | `null` (sensitive) | API token. Falls back to `PROXMOX_VE_API_TOKEN`.                           |
| `pve_insecure`       | `bool`         | `null`             | Skip TLS verification (self-signed certs only). Falls back to `PROXMOX_VE_INSECURE`. |
| `pve_ssh_username`   | `string`       | `"root"`           | SSH user the provider uses to reach the node.                              |
| `vm_name`            | `string`       | _(required)_       | VM name / hostname (valid DNS label).                                       |
| `node_name`          | `string`       | _(required)_       | Proxmox node to create the VM on.                                          |
| `template_id`        | `number`       | _(required)_       | VM ID of the cloud-init template to clone.                                 |
| `vm_id`              | `number`       | `null`             | Explicit VM ID, or null to auto-assign.                                     |
| `cores`              | `number`       | `2`                | CPU cores per socket (1-128).                                               |
| `sockets`            | `number`       | `1`                | CPU sockets (1-4).                                                          |
| `cpu_type`           | `string`       | `"x86-64-v2-AES"`  | Emulated CPU type (`host` for best performance).                           |
| `memory`             | `number`       | `2048`             | Dedicated RAM in MB (>= 16).                                               |
| `disk_size`          | `number`       | `20`               | Disk size in GB (>= template disk).                                        |
| `datastore_id`       | `string`       | `"local-lvm"`      | Storage for the disk + cloud-init drive.                                   |
| `disk_interface`     | `string`       | `"scsi0"`          | Disk bus + index (e.g. `scsi0`, `virtio0`).                                |
| `network_bridge`     | `string`       | `"vmbr0"`          | Bridge to attach the NIC to.                                               |
| `vlan_id`            | `number`       | `null`             | VLAN tag (1-4094), or null for untagged.                                   |
| `ipv4_address`       | `string`       | `"dhcp"`           | `dhcp` or static CIDR like `192.0.2.50/24`.                                |
| `ipv4_gateway`       | `string`       | `null`             | Gateway for static addressing.                                            |
| `dns_servers`        | `list(string)` | `[]`               | DNS servers pushed via cloud-init.                                         |
| `ci_username`        | `string`       | `"tofu"`           | cloud-init user created in the guest.                                      |
| `ci_ssh_public_keys` | `list(string)` | `[]`               | SSH public keys authorized for that user.                                 |
| `ci_password`        | `string`       | `null` (sensitive) | Optional password for the user (key-only login if null).                  |
| `tags`               | `list(string)` | `[]`               | Tags shown in the Proxmox UI.                                              |
| `agent_enabled`      | `bool`         | `true`             | Enable the QEMU guest agent.                                              |
| `started`            | `bool`         | `true`             | Power on after creation.                                                  |
| `start_on_boot`      | `bool`         | `true`             | Auto-start when the node boots.                                           |

---

## Outputs

| Name             | Description                                                              |
| ---------------- | ---------------------------------------------------------------------- |
| `vm_id`          | The assigned Proxmox VM ID.                                            |
| `vm_name`        | The VM's name.                                                         |
| `ipv4_addresses` | All guest IPv4 addresses per interface (list of lists).               |
| `mac_addresses`  | The VM's interface MAC addresses.                                      |
| `primary_ipv4`   | First non-loopback IPv4 reported by the agent (or null if not ready). |

---

## Gotcha: guest-agent IP timeout

When `agent_enabled = true`, OpenTofu waits for the QEMU guest agent to report
an IP address before `apply` finishes. If the source template does **not** have
`qemu-guest-agent` installed and running, the apply will appear to hang and
eventually time out with an error about waiting for the agent / an IP address.

Fixes:

- Best: rebuild your template with `qemu-guest-agent` installed and enabled
  (`systemctl enable --now qemu-guest-agent`), then re-clone.
- Quick workaround for a template without the agent: set `agent_enabled = false`.
  The VM will still be created, but `ipv4_addresses` / `primary_ipv4` will be
  empty because Proxmox has no agent to ask for the guest IP.

This is the single most common first-run issue — if `apply` stalls right after
the clone, this is almost certainly why.
