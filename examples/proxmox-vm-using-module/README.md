# Example: Multiple Proxmox VMs via the `proxmox-vm` module

This example shows how to **consume the reusable local module** at
[`../../modules/proxmox-vm`](../../modules/proxmox-vm) to create **several
Proxmox VE virtual machines at once** from a single map of definitions.

It is the "I want many VMs that share most settings" companion to the
standalone `proxmox-vm` template — the provider authentication and API token
work **exactly the same way** here as in that template.

---

## What this example does

- Configures the `bpg/proxmox` provider **in the root** (`providers.tf`). The
  module never configures a provider — that is always the caller's job.
- Calls the module **once per VM** using `for_each` over the `vms` variable
  (`main.tf`).
- Passes **shared** inputs (`node_name`, `template_id`, `ssh_public_keys`) to
  every VM, and **per-VM** inputs (`cores`, `memory`, `ipv4_address`, ...) from
  each map entry.
- Aggregates the module outputs (`vm_id`, `name`, `ipv4_addresses`,
  `mac_addresses`) into convenient maps keyed by VM name (`outputs.tf`).

Each VM is a **clone** of an existing cloud-init-ready template (`template_id`).

---

## How the module `source` path works

In `main.tf` the module is referenced with a **local relative path**:

```hcl
module "vm" {
  source = "../../modules/proxmox-vm"
  # ...
}
```

The path is **relative to this example directory**. From
`examples/proxmox-vm-using-module/`, going up two levels (`../../`) reaches the
repository root, then down into `modules/proxmox-vm`. Because it is a local
path, `tofu init` copies/links the module directly — there is nothing to
download and no version constraint to set on the module itself.

> The **provider** version is still pinned (in `providers.tf`) and must match
> the version the module declares, so `tofu init` resolves a single compatible
> provider.

---

## Prerequisites

- OpenTofu **>= 1.9.0** (`tofu version`).
- A reachable Proxmox VE host and a **cloud-init-ready VM template** to clone
  (its `vm_id` becomes `template_id`).
- A Proxmox **API token** with permission to clone and manage VMs.
- The **QEMU guest agent** installed in the template if you want the
  `ipv4_addresses` outputs to populate.

---

## Secrets via environment variables (recommended)

Every auth variable defaults to `null`, and the provider falls back to an
environment variable when its argument is `null`. Keep secrets out of files by
exporting them:

| Variable        | Environment variable     | Example                                            |
| --------------- | ------------------------ | -------------------------------------------------- |
| `pve_endpoint`  | `PROXMOX_VE_ENDPOINT`    | `https://pve.example.com:8006/`                    |
| `pve_api_token` | `PROXMOX_VE_API_TOKEN`   | `user@pve!mytoken=xxxxxxxx-xxxx-...`               |
| `pve_insecure`  | `PROXMOX_VE_INSECURE`    | `true`                                             |

```sh
export PROXMOX_VE_ENDPOINT='https://pve.example.com:8006/'
export PROXMOX_VE_API_TOKEN='user@pve!mytoken=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx'
export PROXMOX_VE_INSECURE='true'
```

The `pve_api_token` variable is marked `sensitive = true`, so OpenTofu will not
print it in plan/apply output. **Never commit a real token.**

---

## Usage

```sh
# 1. Copy the example vars and edit them
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars

# 2. Export your API token (and other secrets) as env vars
export PROXMOX_VE_API_TOKEN='user@pve!mytoken=...'

# 3. Initialize (downloads the provider, links the local module)
tofu init

# 4. Review the plan
tofu plan

# 5. Create the VMs
tofu apply

# 6. Inspect results
tofu output vms
```

---

## Defining VMs

VMs are defined in the `vms` map. The **map key is the VM name**, and each
value overrides only the fields you care about — everything else inherits the
module default.

```hcl
vms = {
  "web-01" = {
    cores  = 2
    memory = 2048
  }

  "db-01" = {
    cores        = 4
    memory       = 4096
    disk_size    = 40
    ipv4_address = "192.0.2.50/24" # static IP requires a gateway
    ipv4_gateway = "192.0.2.1"
    vlan_id      = 20
  }
}
```

### Per-VM fields (all optional)

| Field          | Type           | Default  | Notes                                                |
| -------------- | -------------- | -------- | ---------------------------------------------------- |
| `cores`        | `number`       | `2`      | 1–128                                                 |
| `memory`       | `number`       | `2048`   | MiB, >= 16                                            |
| `disk_size`    | `number`       | `20`     | GiB, >= 1                                             |
| `ipv4_address` | `string`       | `"dhcp"` | `"dhcp"` or a CIDR like `192.0.2.50/24`              |
| `ipv4_gateway` | `string`       | `null`   | **required** when `ipv4_address` is static           |
| `vlan_id`      | `number`       | `null`   | VLAN tag; `null` = untagged                          |
| `tags`         | `list(string)` | `[]`     | Proxmox tags                                         |
| `started`      | `bool`         | `true`   | start the VM after creation                          |

Shared settings (`node_name`, `template_id`, `ssh_public_keys`) are top-level
variables and apply to every VM.

---

## Inputs (root variables)

| Name              | Type                  | Default | Description                                                       |
| ----------------- | --------------------- | ------- | ---------------------------------------------------------------- |
| `pve_endpoint`    | `string`              | `null`  | Proxmox API URL; falls back to `PROXMOX_VE_ENDPOINT`.            |
| `pve_api_token`   | `string` (sensitive)  | `null`  | API token; falls back to `PROXMOX_VE_API_TOKEN`.                |
| `pve_insecure`    | `bool`                | `null`  | Skip TLS verify; falls back to `PROXMOX_VE_INSECURE`.           |
| `node_name`       | `string`              | —       | Target Proxmox node (e.g. `pve`).                               |
| `template_id`     | `number`              | —       | `vm_id` of the template to clone.                              |
| `ssh_public_keys` | `list(string)`        | `[]`    | SSH keys injected into every VM via cloud-init.                |
| `vms`             | `map(object)`         | `{}`    | Per-VM definitions; see table above.                           |

## Outputs

| Name                | Description                                                       |
| ------------------- | --------------------------------------------------------------- |
| `vms`               | Map of VM name => `{ vm_id, name, ipv4_addresses, mac_addresses }`. |
| `vm_ids`            | Map of VM name => assigned Proxmox VM id.                       |
| `vm_ipv4_addresses` | Map of VM name => detected IPv4 addresses (guest agent).       |
| `vm_mac_addresses`  | Map of VM name => NIC MAC addresses.                           |

---

## Cleanup

```sh
tofu destroy
```

This removes all VMs defined in `vms`. The source template is **not** touched.
