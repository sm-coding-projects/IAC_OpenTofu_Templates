# Proxmox LXC Container (OpenTofu template)

Creates a single **LXC container** on a Proxmox VE node using the
[`bpg/proxmox`](https://registry.terraform.io/providers/bpg/proxmox/latest/docs)
provider and the `proxmox_virtual_environment_container` resource.

It is meant for homelab and small-business operators: copy the folder, fill in
a few values, and `tofu apply`.

---

## What you get

- One LXC container created from a pre-downloaded OS template (Debian 12 by default).
- Configurable CPU, memory, swap, and root-disk size.
- A single network interface on a bridge, optionally VLAN-tagged, with DHCP or a
  static IPv4 address.
- Optional DNS servers, SSH public keys, and a root password.
- `nesting` enabled by default so you can run Docker/Podman inside the container.

---

## Prerequisites

1. **A running Proxmox VE node** reachable over HTTPS (e.g. `https://pve.example.com:8006/`).

2. **An API token.** In the Proxmox UI:
   `Datacenter -> Permissions -> API Tokens -> Add`.
   Create a token (e.g. user `terraform@pve`, token id `opentofu`) and give the
   user enough privileges to manage containers (the `PVEVMAdmin` role on `/`, or
   a custom role, is typical for a homelab). The token string looks like:

   ```text
   terraform@pve!opentofu=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ```

   > If your token was created with **Privilege Separation** enabled, remember to
   > grant the token itself the role/permissions — not just the user.

3. **The LXC template must already be downloaded on the node.** This template
   only *references* the template file by `template_file_id`; it does not fetch
   it. On the Proxmox host shell:

   ```bash
   pveam update
   pveam available --section system | grep debian-12
   pveam download local debian-12-standard_12.7-1_amd64.tar.zst
   ```

   The resulting volume id (`local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst`)
   is what you pass as `template_file_id`. Adjust the datastore (`local`) and
   filename to match your environment.

4. **OpenTofu >= 1.9.0** installed (`tofu version`).

---

## Secrets via environment variables (recommended)

Auth variables default to `null`. When `null`, the provider reads the matching
environment variable, so you never have to put secrets in `.tf`/`.tfvars` files:

```bash
export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
export PROXMOX_VE_API_TOKEN="terraform@pve!opentofu=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
export PROXMOX_VE_INSECURE="true"   # only if the node uses a self-signed TLS cert
```

| Variable            | Environment variable   | Purpose                                  |
| ------------------- | ---------------------- | ---------------------------------------- |
| `proxmox_endpoint`  | `PROXMOX_VE_ENDPOINT`  | Proxmox API base URL                     |
| `proxmox_api_token` | `PROXMOX_VE_API_TOKEN` | API token (`user@realm!id=uuid`)         |
| `proxmox_insecure`  | `PROXMOX_VE_INSECURE`  | Skip TLS verification (self-signed cert) |

---

## Usage

```bash
# 1. Copy this template somewhere and enter it
cp -r templates/proxmox-lxc my-lxc && cd my-lxc

# 2. Provide your values
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars

# 3. Export the secrets (see above)
export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
export PROXMOX_VE_API_TOKEN="terraform@pve!opentofu=..."
export PROXMOX_VE_INSECURE="true"

# 4. Initialize, review, and apply
tofu init
tofu plan
tofu apply

# 5. Tear it down when finished
tofu destroy
```

---

## Variables

| Name                | Type           | Default                                                       | Description                                                            |
| ------------------- | -------------- | ------------------------------------------------------------ | ---------------------------------------------------------------------- |
| `proxmox_endpoint`  | `string`       | `null`                                                       | Proxmox API URL. `null` -> `PROXMOX_VE_ENDPOINT`.                      |
| `proxmox_api_token` | `string` (sec) | `null`                                                       | API token. `null` -> `PROXMOX_VE_API_TOKEN`.                          |
| `proxmox_insecure`  | `bool`         | `null`                                                       | Skip TLS verify. `null` -> `PROXMOX_VE_INSECURE`.                     |
| `node_name`         | `string`       | _(required)_                                                 | Target Proxmox node name.                                              |
| `vm_id`             | `number`       | `null`                                                       | CTID. `null` auto-assigns. Must be `>= 100`.                           |
| `hostname`          | `string`       | _(required)_                                                 | Container hostname / name.                                             |
| `description`       | `string`       | `"Managed by OpenTofu"`                                      | UI description.                                                        |
| `tags`              | `list(string)` | `["opentofu"]`                                              | Proxmox tags.                                                          |
| `template_file_id`  | `string`       | `"local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst"`   | Volume id of the LXC template (must already exist on the node).        |
| `os_type`           | `string`       | `"debian"`                                                   | OS type (alpine, debian, ubuntu, ...).                                 |
| `cores`             | `number`       | `1`                                                         | CPU cores (1-128).                                                     |
| `memory`            | `number`       | `512`                                                       | RAM in MB.                                                             |
| `swap`              | `number`       | `512`                                                       | Swap in MB (0 disables).                                               |
| `disk_size`         | `number`       | `8`                                                         | Root disk size in GB.                                                  |
| `datastore_id`      | `string`       | `"local-lvm"`                                                | Storage pool for the root filesystem.                                 |
| `network_bridge`    | `string`       | `"vmbr0"`                                                    | Bridge for the NIC.                                                    |
| `vlan_id`           | `number`       | `null`                                                       | VLAN tag (1-4094) or `null` for untagged.                             |
| `ipv4_address`      | `string`       | `"dhcp"`                                                     | `"dhcp"` or static CIDR (e.g. `192.0.2.50/24`).                       |
| `ipv4_gateway`      | `string`       | `null`                                                       | IPv4 gateway for a static address.                                     |
| `dns_servers`       | `list(string)` | `[]`                                                        | DNS servers (empty inherits host DNS).                               |
| `ssh_public_keys`   | `list(string)` | `[]`                                                        | SSH public keys for root.                                              |
| `root_password`     | `string` (sec) | `null`                                                       | Root password (>= 8 chars) or `null` for keys-only.                  |
| `unprivileged`      | `bool`         | `true`                                                      | Run unprivileged (safer).                                            |
| `nesting`           | `bool`         | `true`                                                      | Enable nesting (Docker-in-LXC).                                      |
| `start_on_boot`     | `bool`         | `true`                                                      | Start with the Proxmox host.                                         |
| `started`           | `bool`         | `true`                                                      | Power on after apply.                                                |

`(sec)` = marked `sensitive`.

---

## Outputs

| Name           | Description                                              |
| -------------- | ------------------------------------------------------- |
| `id`           | Internal resource id (`<node>/<vm_id>`).               |
| `vm_id`        | Numeric container ID (CTID).                            |
| `node_name`    | Hosting Proxmox node.                                   |
| `hostname`     | Configured hostname.                                    |
| `ipv4_address` | The IPv4 address you configured (`dhcp` or static CIDR). |

> Unlike VMs, the container resource does not reliably report a discovered IP
> list. When you use `dhcp`, find the leased address in the Proxmox UI or the
> container console (`pct exec <vmid> -- ip a`).

---

## Notes & gotchas

- **Unprivileged vs privileged.** `unprivileged = true` (the default) is the
  recommended, more secure mode and is fine for the vast majority of workloads.
  Set it to `false` only when you have a specific need (some kernel features,
  certain bind mounts). Changing `unprivileged` after creation forces the
  container to be recreated.
- **Docker / Podman inside LXC.** Running containers-in-a-container requires the
  `nesting` feature, which is enabled here by default (`nesting = true`). For
  unprivileged + Docker you may additionally need `keyctl` and/or `fuse`; those
  are intentionally left out of this minimal template — add them to the
  `features {}` block in `main.tf` if your workload needs them.
- **Template must exist first.** A `template_file_id` that is not present on the
  node will cause the apply to fail. Download it with `pveam` (see Prerequisites).
- **Static IP needs a gateway.** If you set a static `ipv4_address`, also set
  `ipv4_gateway`. With `ipv4_address = "dhcp"` the gateway is ignored.
- **SSH keys vs password.** Prefer `ssh_public_keys`. Only set `root_password`
  if you need console/password login; it is marked sensitive.
- **Provider docs:**
  <https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_container>
