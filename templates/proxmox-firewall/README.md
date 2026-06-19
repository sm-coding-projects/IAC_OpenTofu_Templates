# Proxmox-native Firewall (cluster-level + per-VM example)

This OpenTofu template configures the **built-in Proxmox VE firewall** using the
[`bpg/proxmox`](https://registry.terraform.io/providers/bpg/proxmox/latest/docs)
provider. It:

- Enables the **cluster (datacenter) firewall** with a secure default
  `DROP` input policy and `ACCEPT` output policy.
- Creates named **aliases** (`lan`, `admin_host`) so rules read clearly.
- Creates an **IPSet** (`trusted_admins`) bundling your trusted CIDRs.
- Creates reusable **security groups** (`mgmt` = SSH + ping from your admin
  host, `web` = HTTP/HTTPS from anywhere).
- Turns on the **per-VM firewall** for one VM and attaches the `mgmt` group
  plus a "trusted LAN" allow-rule. Everything else is denied by default.

It is meant for homelab and small-business operators who want
infrastructure-as-code firewall rules they can copy, fill in, and apply.

---

## ⚠️ LOCKOUT WARNING — read before you apply

This template sets the cluster default **input policy to `DROP`**. With `DROP`,
**anything not explicitly allowed is blocked**, which can lock you out if you
are not careful.

Before running `tofu apply`:

1. **Set `admin_source_cidr` to the exact source you manage from** (e.g. your
   workstation IP as a `/32`). The `mgmt` security group allows SSH + ping from
   this source to the protected VM.
2. **Ensure you can still reach the Proxmox NODE itself.** This template manages
   the **cluster policy** and the **VM rules**. It does **not** create
   node-level management allow-rules for the Proxmox web UI (`8006`) or node
   SSH (`22`). Make sure a datacenter/node allow-rule exists for your admin IP,
   or that you have console/IPMI/KVM access, before enabling `DROP`.
3. **Keep a console session open** (Proxmox shell, IPMI, or KVM) while applying
   so you can roll back if something goes wrong.

If you are unsure, set `default_input_policy = "ACCEPT"` first, verify your
allow-rules work, then switch to `"DROP"`.

---

## How the Proxmox firewall layers interact

The Proxmox firewall is evaluated at **three levels**, all of which must
cooperate for traffic to flow:

| Level             | What it controls                                          | Managed here?                                  |
| ----------------- | -------------------------------------------------------- | ---------------------------------------------- |
| **Datacenter**    | Master on/off switch + cluster-wide default policies and shared objects (aliases, IPSets, security groups). | Yes (`proxmox_virtual_environment_cluster_firewall` + aliases/ipset/security groups). |
| **Node (host)**   | Rules protecting the Proxmox host itself (web UI, host SSH). | **No** — you must add host management rules yourself. |
| **VM / Container**| Per-guest on/off switch, default policy, and rules.      | Yes (`proxmox_virtual_environment_firewall_options` + `..._firewall_rules`). |

Key points:

- The **master switch** at the datacenter level (`enable_cluster_firewall`)
  must be on, **and** the per-VM firewall (`enabled = true` in firewall
  options) must be on, before any VM rule has an effect.
- A VM also needs the firewall enabled on its **network device** in Proxmox
  (the per-NIC "Firewall" checkbox). This template does not manage the VM's
  NICs; enable that checkbox on the VM's network device (it is on by default
  for new VMs in recent Proxmox versions).
- Aliases, IPSets, and security groups are **cluster-wide objects** referenced
  by name. An alias is referenced in a rule's `source`/`dest` with a leading
  `+`, e.g. `+admin_host`. An IPSet is referenced with a leading `+` too.

---

## Prerequisites

- **OpenTofu >= 1.9.0** installed (`tofu version`).
- A reachable **Proxmox VE** cluster/host and its API endpoint
  (e.g. `https://pve.example.com:8006/`).
- An **API token** (recommended) created in Proxmox:
  *Datacenter → Permissions → API Tokens*. Give it sufficient privileges to
  manage the firewall (e.g. a role including `Sys.Modify` /
  `Sys.Audit`, plus `VM.Config.Network` for VM-level firewall changes).
- The **VM you want to protect** must already exist; note its `node_name` and
  numeric `vm_id`.

---

## Secrets via environment variables

Auth variables default to `null`. When a provider argument is `null`, the
provider reads the matching environment variable. Export these in your shell
(never commit them):

```sh
# Recommended: API token auth
export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
export PROXMOX_VE_API_TOKEN="terraform@pve!mytoken=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

# Self-signed cert (homelab)? then also:
export PROXMOX_VE_INSECURE="true"

# --- OR username/password auth (less preferred) ---
# export PROXMOX_VE_USERNAME="terraform@pve"
# export PROXMOX_VE_PASSWORD="your-strong-password"
```

| Provider argument | Variable        | Environment variable      |
| ----------------- | --------------- | ------------------------- |
| `endpoint`        | `pve_endpoint`  | `PROXMOX_VE_ENDPOINT`     |
| `api_token`       | `pve_api_token` | `PROXMOX_VE_API_TOKEN`    |
| `username`        | `pve_username`  | `PROXMOX_VE_USERNAME`     |
| `password`        | `pve_password`  | `PROXMOX_VE_PASSWORD`     |
| `insecure`        | `pve_insecure`  | `PROXMOX_VE_INSECURE`     |

---

## Variables

| Variable                  | Type     | Default            | Description                                                                 |
| ------------------------- | -------- | ------------------ | --------------------------------------------------------------------------- |
| `pve_endpoint`            | string   | `null`             | Proxmox API endpoint. Falls back to `PROXMOX_VE_ENDPOINT`.                   |
| `pve_api_token`           | string   | `null` (sensitive) | API token `user@realm!id=secret`. Falls back to `PROXMOX_VE_API_TOKEN`.      |
| `pve_username`            | string   | `null`             | Username for password auth. Falls back to `PROXMOX_VE_USERNAME`.             |
| `pve_password`            | string   | `null` (sensitive) | Password for password auth. Falls back to `PROXMOX_VE_PASSWORD`.             |
| `pve_insecure`            | bool     | `null`             | Skip TLS verification (homelab self-signed certs only). Falls back to `PROXMOX_VE_INSECURE`. |
| `node_name`               | string   | _(required)_       | Proxmox node hosting the VM to protect.                                      |
| `vm_id`                   | number   | _(required)_       | Numeric ID of the VM to protect (>= 100).                                    |
| `lan_cidr`                | string   | `192.168.0.0/16`   | Trusted LAN CIDR; builds the `lan` alias. Validated as a CIDR.               |
| `admin_source_cidr`       | string   | _(required)_       | Trusted management source CIDR (SSH + ping allowed). Validated as a CIDR.    |
| `ssh_port`                | number   | `22`               | SSH port on the protected VM (1–65535).                                      |
| `enable_cluster_firewall` | bool     | `true`             | Master switch enabling the firewall cluster-wide.                           |
| `default_input_policy`    | string   | `DROP`             | Cluster default input policy. One of `ACCEPT`, `REJECT`, `DROP`.            |
| `default_output_policy`   | string   | `ACCEPT`           | Cluster default output policy. One of `ACCEPT`, `REJECT`, `DROP`.           |

---

## Run

```sh
# 1. Copy and edit the example variables (non-secrets).
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars            # set node_name, vm_id, admin_source_cidr, ...

# 2. Export your secrets (see "Secrets via environment variables" above).
export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
export PROXMOX_VE_API_TOKEN="terraform@pve!mytoken=..."

# 3. Initialize, review, and apply.
tofu init
tofu plan      # READ THE PLAN. Confirm your admin allow-rules are present.
tofu apply     # keep a console session open in case of lockout!
```

To remove everything this template created:

```sh
tofu destroy
```

> **Tip:** `tofu destroy` disables the per-VM firewall and removes the rules,
> aliases, IPSet, and security groups, and reverts the cluster firewall to its
> declared state. It does **not** restore node-level rules you manage outside
> this template.

---

## Outputs

| Output                     | Description                                              |
| -------------------------- | ------------------------------------------------------- |
| `cluster_firewall_enabled` | Whether the cluster firewall is enabled.                |
| `security_group_names`     | Names of the created security groups (`mgmt`, `web`).   |
| `alias_names`              | Names of the created aliases (`lan`, `admin_host`).     |
| `ipset_name`               | Name of the created IPSet (`trusted_admins`).           |
| `protected_vm_id`          | The VM ID the per-VM firewall was applied to.           |
| `protected_vm_note`        | Human-readable summary of what was protected and how.   |

---

## Customizing

- **Make the VM a public web server:** uncomment the `web` security-group
  `rule` block in `main.tf` (section 6) and add the `web` group to that
  resource's `depends_on`.
- **Add more trusted sources:** add `cidr {}` blocks to the `trusted_admins`
  IPSet, or additional aliases, and reference them in rules with a leading `+`.
- **Protect multiple VMs:** copy the `firewall_options` and `firewall_rules`
  resources (give them unique names) or convert them to use `for_each` over a
  map of VMs.
