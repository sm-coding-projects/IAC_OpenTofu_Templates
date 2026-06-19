# IAC_OpenTofu — Reusable OpenTofu Templates for Homelabs & Small Business

A curated, copy-and-run library of [OpenTofu](https://opentofu.org/)
infrastructure templates for **Proxmox VE**, **MikroTik RouterOS**,
**OPNsense**, and **Cisco IOS-XE**. Clone the repo, copy a template, fill in a
few values, and deploy — no prior Infrastructure-as-Code experience required.

---

## Table of contents

1. [Overview](#1-overview)
2. [Repository structure](#2-repository-structure)
3. [Prerequisites](#3-prerequisites)
4. [Quick start](#4-quick-start)
5. [Authentication & secrets](#5-authentication--secrets)
   - [Proxmox (bpg/proxmox)](#proxmox-bpgproxmox)
   - [MikroTik (terraform-routeros/routeros)](#mikrotik-terraform-routerosrouteros)
   - [OPNsense (browningluke/opnsense)](#opnsense-browninglukeopnsense)
   - [Cisco IOS-XE (CiscoDevNet/iosxe)](#cisco-ios-xe-ciscodevnetiosxe)
6. [State management](#6-state-management)
7. [Available templates](#7-available-templates)
8. [Extending the repo](#8-extending-the-repo)
9. [Troubleshooting](#9-troubleshooting)
10. [Contributing, security disclaimer & license](#10-contributing-security-disclaimer--license)

---

## 1. Overview

**IAC_OpenTofu** is a collection of small, focused, production-shaped OpenTofu
templates aimed at homelab and small-business operators. Each template
provisions one thing well — a Proxmox VM, a set of firewall rules, a router's
DHCP/NAT config, VLANs on a switch — and is documented so a newcomer can deploy
it on the first try.

OpenTofu is the open-source fork of Terraform, and its configuration language is
HCL, so every template here is also compatible with Terraform (swap the `tofu`
command for `terraform` if you prefer).

---

## 2. Repository structure

```text
IAC_OpenTofu/
├── README.md                          # This guide — the front door of the repo.
├── LICENSE                            # MIT license.
├── .gitignore                         # Blocks state, tfvars, keys, and .terraform/.
├── .editorconfig                      # Consistent 2-space HCL formatting across editors.
├── CONTRIBUTING.md                    # How to add a new template.
├── modules/
│   └── proxmox-vm/                    # Reusable Proxmox VM module (called by templates/examples).
├── templates/
│   ├── proxmox-vm/                    # Cloud-init Linux VM cloned from a template.
│   ├── proxmox-lxc/                   # LXC container on Proxmox.
│   ├── proxmox-firewall/             # Cluster + VM firewall rules, security groups, aliases.
│   ├── opnsense-firewall/            # Firewall rules, aliases, and NAT on an OPNsense appliance.
│   ├── mikrotik-router/              # Interfaces, DHCP server, NAT, firewall, and DNS on RouterOS.
│   ├── mikrotik-switch/              # Bridge VLAN filtering, VLANs, and port config on RouterOS.
│   ├── cisco-switch/                 # IOS-XE VLANs and interface configuration.
│   ├── paloalto-panos/              # PAN-OS NGFW zones, objects, security & NAT policy (panos v2).
│   ├── fortinet-fortigate/          # FortiGate policies, objects, VIP/DNAT, routes (FortiOS REST API).
│   └── cisco-firepower-fmc/         # Cisco FTD access control & NAT via FMC/cdFMC, with deploy.
├── docs/
│   └── enterprise-firewalls.md       # Shared operational guide for the enterprise NGFW templates.
└── examples/
    └── proxmox-vm-using-module/      # End-to-end example that consumes modules/proxmox-vm.
```

Each `templates/*` directory holds exactly six files: `providers.tf`,
`variables.tf`, `main.tf`, `outputs.tf`, `terraform.tfvars.example`, and
`README.md`.

---

## 3. Prerequisites

### Install OpenTofu

Full instructions: <https://opentofu.org/docs/intro/install/>

- **macOS (Homebrew):**

  ```bash
  brew update
  brew install opentofu
  ```

- **Linux:** use the official convenience installer or your package manager
  (`.deb`/`.rpm` repos, Snap, or the standalone script). See the install page
  above for the Debian/Ubuntu (`apt`), RHEL/Fedora (`dnf`/`yum`), and Alpine
  (`apk`) repository setup.

- **Windows:** install via [Chocolatey](https://chocolatey.org/)
  (`choco install opentofu`), [winget](https://learn.microsoft.com/windows/package-manager/)
  (`winget install OpenTofu.Tofu`), or download the standalone `.zip` from the
  install page and add it to your `PATH`.

Verify the install:

```bash
tofu version    # should report v1.9.0 or newer
```

### Target systems

You need a reachable target appliance for whichever template you use:

- A **Proxmox VE** host/cluster (v8.x recommended) with a VM/LXC template to
  clone.
- A **MikroTik** device running **RouterOS v7+**.
- An **OPNsense** firewall appliance.
- A **Cisco** device running **IOS-XE** with RESTCONF support.

### Templates & providers used

| Provider                       | OpenTofu registry source        | Pinned version |
| ------------------------------ | ------------------------------- | -------------- |
| Proxmox VE                     | `bpg/proxmox`                   | `~> 0.110.0`   |
| MikroTik RouterOS              | `terraform-routeros/routeros`   | `~> 1.99`      |
| OPNsense                       | `browningluke/opnsense`         | `~> 0.24.0`    |
| Cisco IOS-XE                   | `CiscoDevNet/iosxe`             | `~> 0.18.0`    |

The minimum OpenTofu version for every template is `>= 1.9.0`.

---

## 4. Quick start

The workflow is the same for every template:

```bash
# 1. Clone the repo and pick a template.
git clone https://github.com/<your-fork>/IAC_OpenTofu.git
cd IAC_OpenTofu/templates/proxmox-vm        # ...or any other template dir

# 2. Copy the example variables file and edit it with YOUR values.
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars                     # fill in hostnames, IDs, sizes, etc.

# 3. Export the credentials for the target system (see "Authentication & secrets").
export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
export PROXMOX_VE_API_TOKEN="root@pam!tofu=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

# 4. Download the pinned providers.
tofu init

# 5. Preview exactly what will change. Review this carefully.
tofu plan

# 6. Apply the change.
tofu apply

# 7. When you are done and want to remove everything this template created:
tofu destroy
```

> Tip: run `tofu fmt` after editing `.tf` files to keep them canonically
> formatted.

---

## 5. Authentication & secrets

No template hardcodes credentials. Each authentication variable defaults to
`null`, and the provider falls back to its environment variable when the
argument is `null`. **Set the env vars in your shell (or a secrets manager) — do
not put real secrets in `terraform.tfvars`.**

### Proxmox (bpg/proxmox)

**Create an API token**

1. In the Proxmox web UI go to **Datacenter → Permissions → API Tokens**.
2. Click **Add**, choose the user (e.g. `root@pam` or a dedicated `tofu@pve`
   user), and set a **Token ID** (e.g. `tofu`).
3. **Uncheck "Privilege Separation"** so the token inherits the user's
   privileges — *or* leave it checked and grant the token the role explicitly
   under **Datacenter → Permissions** (Add → API Token Permission).
4. Copy the generated secret immediately; it is shown only once.

**Token format:** `USER@REALM!TOKENID=UUID`
(for example `tofu@pve!tofu=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`).

**Endpoint URL format:** `https://HOST:8006/` — **include the trailing slash**.

**Required privileges** — grant a role with at least:
`VM.Allocate`, `VM.Clone`, `VM.Config.*`, `VM.Monitor`, `VM.Audit`,
`VM.PowerMgmt`, `Datastore.AllocateSpace`, `Datastore.Audit`, `Sys.Audit`, and
`SDN.Use`. The built-in **`PVEVMAdmin`** role is a convenient superset for VM
work.

**Environment variables the provider reads:**

| Variable                  | Purpose                                                        |
| ------------------------- | ------------------------------------------------------------- |
| `PROXMOX_VE_ENDPOINT`     | API endpoint, `https://HOST:8006/`.                          |
| `PROXMOX_VE_API_TOKEN`    | API token `USER@REALM!TOKENID=UUID`.                          |
| `PROXMOX_VE_INSECURE`     | `true` to skip TLS verification (self-signed certs).         |
| `PROXMOX_VE_USERNAME` / `PROXMOX_VE_PASSWORD` | Username/password auth (alternative to a token). |
| `PROXMOX_VE_SSH_USERNAME` / `PROXMOX_VE_SSH_PASSWORD` / `PROXMOX_VE_SSH_PRIVATE_KEY` | SSH connection used for operations the API cannot perform (e.g. some file uploads). |

```bash
export PROXMOX_VE_ENDPOINT="https://pve.example.com:8006/"
export PROXMOX_VE_API_TOKEN="tofu@pve!tofu=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
export PROXMOX_VE_INSECURE="true"   # only if your host uses a self-signed cert
```

### MikroTik (terraform-routeros/routeros)

**RouterOS v7+ is required.** Enable the REST API over HTTPS by creating a
certificate and enabling the `www-ssl` service. Run this on the RouterOS CLI
(Winbox terminal or SSH):

```routeros
# 1. Create a self-signed certificate.
/certificate add name=rest-api common-name=router.example.com key-size=2048 days-valid=3650
/certificate sign rest-api

# 2. Point the HTTPS (www-ssl) service at it and enable the service.
/ip/service set www-ssl certificate=rest-api disabled=no
```

The provider connects to the REST API at `https://HOST` (the provider argument
is **`hosturl`**).

**Environment variables the provider reads:**

| Variable             | Purpose                                                         |
| -------------------- | ------------------------------------------------------------- |
| `ROS_HOSTURL`        | Base URL, `https://HOST` (maps to the `hosturl` argument).    |
| `ROS_USERNAME`       | RouterOS username.                                            |
| `ROS_PASSWORD`       | RouterOS password.                                            |
| `ROS_INSECURE`       | `true` to skip TLS verification (self-signed certs).         |
| `ROS_CA_CERTIFICATE` | Path to a CA certificate to trust the device cert.           |

> The legacy `MIKROTIK_*` variable names refer to a different/older provider;
> this repo uses the `ROS_*` names of `terraform-routeros/routeros`.

```bash
export ROS_HOSTURL="https://router.example.com"
export ROS_USERNAME="tofu"
export ROS_PASSWORD="CHANGE_ME"
export ROS_INSECURE="true"   # only if the device uses a self-signed cert
```

### OPNsense (browningluke/opnsense)

**Create an API key + secret**

1. In the OPNsense web UI go to **System → Access → Users**.
2. Edit the user you want to automate with (create a dedicated one if you can).
3. In the **API keys** section click **+** to generate a key/secret pair —
   OPNsense downloads a file containing both. The secret is shown only here.

**Environment variables the provider reads:**

| Variable                    | Purpose                                              |
| --------------------------- | --------------------------------------------------- |
| `OPNSENSE_URI`              | Appliance URL, `https://HOST`.                      |
| `OPNSENSE_API_KEY`          | The API key.                                        |
| `OPNSENSE_API_SECRET`       | The API secret.                                     |
| `OPNSENSE_ALLOW_INSECURE`   | `true` to skip TLS verification (self-signed cert). |

```bash
export OPNSENSE_URI="https://opnsense.example.com"
export OPNSENSE_API_KEY="CHANGE_ME"
export OPNSENSE_API_SECRET="CHANGE_ME"
export OPNSENSE_ALLOW_INSECURE="true"   # only if the cert is self-signed
```

### Cisco IOS-XE (CiscoDevNet/iosxe)

**Enable RESTCONF** on the device:

```cisco
configure terminal
 aaa new-model
 username tofu privilege 15 secret CHANGE_ME
 ip http secure-server
 restconf
end
write memory
```

**Environment variables the provider reads:**

| Variable           | Purpose                                              |
| ------------------ | --------------------------------------------------- |
| `IOSXE_URL`        | Device URL, `https://HOST`.                         |
| `IOSXE_USERNAME`   | Device username.                                    |
| `IOSXE_PASSWORD`   | Device password.                                    |
| `IOSXE_INSECURE`   | `true` to skip TLS verification (self-signed cert). |

```bash
export IOSXE_URL="https://switch.example.com"
export IOSXE_USERNAME="tofu"
export IOSXE_PASSWORD="CHANGE_ME"
export IOSXE_INSECURE="true"   # only if the cert is self-signed
```

> **NEVER commit real `terraform.tfvars`, tokens, or state files.** Keep secrets
> in environment variables or a secrets manager. The repo's `.gitignore` blocks
> `*.tfvars`, `*.tfstate*`, `*.pem`, and `*.key` for you — do not override it.

---

## 6. State management

OpenTofu records what it created in a **state file**. By default this is a local
`terraform.tfstate` in the template directory.

- **Local state (the default)** is perfect for a single operator on one
  machine: nothing to configure, no extra services.
- **Remote state** stores the file in a shared, durable backend and adds
  **locking** so two people (or two CI jobs) cannot apply at the same time.
  Switch to a remote backend when you have a **team**, need **state locking**,
  or want **durability/versioning** beyond your laptop.

OpenTofu supports many backends — `s3`, `http`, `pg` (PostgreSQL), `gcs`,
`azurerm`, and more. To use one, add a `backend` block inside the `terraform {}`
block in `providers.tf`. Example (commented out — uncomment and fill in to use):

```hcl
# terraform {
#   backend "s3" {
#     bucket         = "my-tofu-state"          # an existing S3 (or S3-compatible) bucket
#     key            = "proxmox-vm/terraform.tfstate"
#     region         = "us-east-1"
#     dynamodb_table = "my-tofu-locks"          # DynamoDB table for state locking
#     encrypt        = true                      # encrypt the object at rest
#   }
# }
```

> **State can contain secrets in plaintext** (passwords, generated keys, IPs).
> Protect it: restrict access to the backend, enable encryption at rest, and
> never commit `*.tfstate` to git. OpenTofu also supports
> [state encryption](https://opentofu.org/docs/language/state/encryption/) for
> an extra layer of protection.

---

## 7. Available templates

| Template            | What it provisions                                                        | Provider                       | README                                            |
| ------------------- | ------------------------------------------------------------------------- | ------------------------------ | ------------------------------------------------- |
| `proxmox-vm`        | Cloud-init Linux VM cloned from a template                                | `bpg/proxmox`                  | [templates/proxmox-vm/README.md](templates/proxmox-vm/README.md) |
| `proxmox-lxc`       | LXC container                                                             | `bpg/proxmox`                  | [templates/proxmox-lxc/README.md](templates/proxmox-lxc/README.md) |
| `proxmox-firewall`  | Cluster + VM firewall rules, security groups, aliases                     | `bpg/proxmox`                  | [templates/proxmox-firewall/README.md](templates/proxmox-firewall/README.md) |
| `opnsense-firewall` | Firewall rules, aliases, NAT on an OPNsense appliance                     | `browningluke/opnsense`        | [templates/opnsense-firewall/README.md](templates/opnsense-firewall/README.md) |
| `mikrotik-router`   | Interfaces, DHCP server, NAT, firewall, DNS                              | `terraform-routeros/routeros`  | [templates/mikrotik-router/README.md](templates/mikrotik-router/README.md) |
| `mikrotik-switch`   | Bridge VLAN filtering, VLANs, port config                                | `terraform-routeros/routeros`  | [templates/mikrotik-switch/README.md](templates/mikrotik-switch/README.md) |
| `cisco-switch`      | IOS-XE VLANs + interface configuration                                    | `CiscoDevNet/iosxe`            | [templates/cisco-switch/README.md](templates/cisco-switch/README.md) |
| `paloalto-panos`    | PAN-OS NGFW zones, address/service objects, ordered security & NAT policy  | `PaloAltoNetworks/panos` (v2)  | [templates/paloalto-panos/README.md](templates/paloalto-panos/README.md) |
| `fortinet-fortigate` | FortiGate firewall policies, objects, VIP/DNAT, static routes (REST API)  | `fortinetdev/fortios`          | [templates/fortinet-fortigate/README.md](templates/fortinet-fortigate/README.md) |
| `cisco-firepower-fmc` | Cisco FTD objects, access control policy & rules, FMC deploy             | `CiscoDevNet/fmc` (v2)         | [templates/cisco-firepower-fmc/README.md](templates/cisco-firepower-fmc/README.md) |

> ⚠️ **Enterprise NGFW templates** (`paloalto-panos`, `fortinet-fortigate`,
> `cisco-firepower-fmc`) are production/advanced. They use a staging→activation
> model (PAN-OS commit, FortiOS direct REST apply, FMC deploy) with
> order-sensitive, first-match rules. **Read the
> [enterprise firewall operations guide](docs/enterprise-firewalls.md) first** —
> it covers commit/deploy semantics, rule ordering, lockout safety,
> least-privilege API access, brownfield import, and state sensitivity.

In addition:

- **`modules/proxmox-vm`** — a reusable module that encapsulates Proxmox VM
  creation so you can call it from your own configurations.
- **`examples/proxmox-vm-using-module`** — a complete, runnable example that
  consumes `modules/proxmox-vm` to show the module-based workflow.

---

## 8. Extending the repo

To add a new template, follow the standard six-file layout
(`providers.tf`, `variables.tf`, `main.tf`, `outputs.tf`,
`terraform.tfvars.example`, `README.md`), pin provider versions with `~>` after
checking the registry, use fake placeholders only, and run
`tofu fmt -recursive` and `tofu validate` before opening a PR. Full step-by-step
instructions are in [CONTRIBUTING.md](CONTRIBUTING.md).

---

## 9. Troubleshooting

**`401 Unauthorized` / `403 Forbidden` on apply.**
The credential is wrong or lacks privileges. Re-check the token/key value, make
sure you exported the right environment variables, and confirm the role grants
the privileges listed in [Authentication & secrets](#5-authentication--secrets).
For Proxmox specifically, an authenticated-but-forbidden error usually means the
token has **Privilege Separation** enabled without an explicit role grant.

**TLS verification fails with a self-signed certificate.**
Best fix: trust the device's CA certificate
(`ROS_CA_CERTIFICATE`, or import the cert into your system trust store). As a
**last resort** for a lab, set the provider's insecure option
(`PROXMOX_VE_INSECURE`, `ROS_INSECURE`, `OPNSENSE_ALLOW_INSECURE`, or
`IOSXE_INSECURE`) to `true`. Do not disable verification against systems you
care about.

**Proxmox apply hangs "waiting for an IP" (QEMU guest-agent timeout).**
When `agent { enabled = true }` is set, the provider waits for the QEMU guest
agent to report the VM's IP. If the agent is not installed/running in the guest,
the apply blocks until it times out. Fix it by installing and enabling
`qemu-guest-agent` inside the VM image (and enabling the agent in the VM
options), or set the agent to disabled if you do not need agent-reported IPs.

**RouterOS REST API connection refused / TLS errors.**
Confirm the `www-ssl` service is **enabled** with a valid certificate
(`/ip/service print`), that `ROS_HOSTURL` uses the **`https://`** scheme, and
that the device is on **RouterOS v7** — the REST API does not exist on v6.

---

## 10. Contributing, security disclaimer & license

**Contributing.** Contributions are welcome — see
[CONTRIBUTING.md](CONTRIBUTING.md) for the template layout, formatting,
validation, and PR process.

**Security disclaimer.** These templates are **starting points**, not hardened
production configurations. **Review every config before using it in
production** — default firewall and access rules may be more permissive than you
want, and example values are intentionally minimal. You are responsible for the
security of what you deploy.

**License.** Released under the MIT License — see [LICENSE](LICENSE).
# IAC_OpenTofu_Templates
