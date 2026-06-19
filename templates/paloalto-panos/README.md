# Palo Alto Networks PAN-OS NGFW Template

Directly manage a **standalone PAN-OS next-generation firewall** as code using
the [`PaloAltoNetworks/panos`](https://registry.terraform.io/providers/PaloAltoNetworks/panos/latest)
provider (**v2.x**) and [OpenTofu](https://opentofu.org/).

> This is an **advanced / production** template. PAN-OS changes can disrupt
> traffic or lock you out. Read the **COMMIT** and **LOCKOUT** sections below
> before you apply, and review the cross-platform operational guide:
> [../../docs/enterprise-firewalls.md](../../docs/enterprise-firewalls.md).

This template builds a small, **default-deny** policy on one Virtual System
(`vsys1` by default):

- **Administrative tags** (`managed-by-tofu`, `egress`) — colored labels for
  grouping/annotating objects and rules.
- **Security zones**: `trust`, `untrust`, `dmz` (zones only — interfaces are not
  moved into them by default).
- **Address objects**: `internal-net`, `admin-host`, `dmz-web-host`,
  `public-service-ip` + a static **address group** `internal-hosts`.
- **Service objects**: a custom TCP (`svc-custom-tcp`) and custom UDP
  (`svc-custom-udp`) + a **service group** `svcgrp-custom`.
- **Security policy** — the entire ordered rulebase in ONE
  `panos_security_policy`: allow trust→untrust web (App-ID, application-default),
  trust→dmz app, inbound untrust→dmz HTTPS (post-NAT), admin→dmz management, and
  a terminal **deny-all** rule with logging (kept **last**).
- **NAT policy** — the entire rulebase in ONE `panos_nat_policy`: outbound
  **source NAT** (dynamic-ip-and-port behind the egress interface) and inbound
  **destination NAT** publishing the DMZ web host over HTTPS.
- **(Commented out)** a layer-3 interface example and an optional auto-commit
  helper — both disabled by default for safety.

---

## ⚠️ COMMIT — your changes are INERT until you commit

The panos v2 provider writes to the firewall's **candidate configuration**.
**`tofu apply` does NOT commit.** Your rules are not enforced until a commit
runs. The v2 provider has **no commit resource and no commit data source**.

**Recommended (default) workflow:** apply with OpenTofu, then **commit on the
firewall** once you have reviewed the candidate config:

- **Web UI:** top-right **Commit → Commit**.
- **CLI:** `commit`.
- **Pipeline:** a reviewed/approved step that calls the PAN-OS XML API
  (`type=commit&cmd=<commit></commit>`).

`main.tf` includes an **optional, commented-out** `terraform_data` + `local-exec`
helper that calls the commit API on apply. **Auto-committing on every apply is
risky on production** (a bad plan goes live with no review gate) — enable it only
deliberately. See [../../docs/enterprise-firewalls.md](../../docs/enterprise-firewalls.md)
for the staging → activation pattern.

---

## ⚠️ LOCKOUT WARNING — rule order and interfaces

- `panos_security_policy` manages the **entire ordered rulebase**. Rules are
  evaluated **top-down, first match wins**. The final **deny-all** rule drops
  everything not explicitly allowed. If you reorder so deny-all is not last, or
  remove an allow rule your own access depends on, you can **drop management
  traffic and lock yourself out**.
- The **layer-3 interface** example and anything touching **management access**
  are **commented out** in `main.tf`. Changing interfaces/management access can
  sever your connection. Keep **out-of-band / console** access available.
- Because changes are inert until **commit** (see above), you can review the
  candidate config and **revert before committing** if a plan looks wrong.

---

## Prerequisites

1. **A PAN-OS NGFW** (PAN-OS **10.1+** recommended) reachable over HTTPS, or a
   **Panorama** appliance (see the Panorama note below).
2. **OpenTofu >= 1.9.0** installed (`tofu version`). (The panos v2 provider
   itself requires Terraform/OpenTofu 1.8+.)
3. **API access** for a dedicated admin (see below). API key auth is preferred.

### Create a least-privilege API admin and key

1. In the PAN-OS web UI go to **Device → Admin Roles** and create a role that
   grants only the XML/REST API and the config areas this template touches
   (Objects, Policies; plus Network if you enable interface management). Scope
   it down for production — do not reuse a full superuser for automation.
2. Go to **Device → Administrators**, create a dedicated admin (e.g. `tofu-api`),
   assign the role above, and commit.
3. **Generate the API key** for that admin, either:
   - **API:** `https://<fw>/api/?type=keygen&user=<admin>&password=<password>`
     (returns `<key>...</key>`), or
   - **UI:** some versions expose key generation under the admin/API settings.
4. Use the returned key as `PANOS_API_KEY`.

> **Panorama variant:** point `panos_hostname` at Panorama and change each
> resource's `location` from `vsys = { name = var.vsys }` to a
> `device_group = { name = "...", rulebase = "pre-rulebase" }` location for
> policies, and a `template`/`template_stack` location for zones/interfaces.
> Shared objects can use `location = { shared = {} }`. The `vsys` concept
> (a logical firewall partition) on a standalone box is replaced by device
> groups + templates under Panorama. See `main.tf` comments and the shared guide.

---

## Secrets via environment variables (recommended)

This template never hardcodes secrets. Each auth variable defaults to `null`,
and the provider falls back to the matching environment variable when the
variable is null. Export them in your shell:

```sh
export PANOS_HOSTNAME="fw01.example.com"
export PANOS_API_KEY="your-real-api-key"          # preferred auth
# OR username/password auth (used only if no API key is set):
# export PANOS_USERNAME="tofu-api"
# export PANOS_PASSWORD="your-real-password"
# export PANOS_SKIP_VERIFY_CERTIFICATE="false"    # "true" only for a lab self-signed cert
```

| Variable                        | Environment variable            | Notes                                  |
| ------------------------------- | ------------------------------- | -------------------------------------- |
| `panos_hostname`                | `PANOS_HOSTNAME`                | NGFW/Panorama hostname or IP           |
| `panos_api_key`                 | `PANOS_API_KEY`                 | sensitive — preferred auth             |
| `panos_username`                | `PANOS_USERNAME`                | alternative auth                       |
| `panos_password`                | `PANOS_PASSWORD`                | sensitive — alternative auth           |
| `panos_skip_verify_certificate` | `PANOS_SKIP_VERIFY_CERTIFICATE` | skip TLS verify (lab self-signed only) |

You may instead place non-secret values in `terraform.tfvars`, but **do not put
the API key or password in a committed file**.

---

## Variables

| Variable                        | Type     | Default               | Description                                                              |
| ------------------------------- | -------- | --------------------- | ------------------------------------------------------------------------ |
| `panos_hostname`                | `string` | `null`                | NGFW/Panorama hostname or IP. Null → `PANOS_HOSTNAME`.                    |
| `panos_api_key`                 | `string` 🔒 | `null`             | API key (preferred). Null → `PANOS_API_KEY`.                             |
| `panos_username`                | `string` | `null`                | Admin username (alternative auth). Null → `PANOS_USERNAME`.              |
| `panos_password`                | `string` 🔒 | `null`             | Admin password. Null → `PANOS_PASSWORD`.                                  |
| `panos_skip_verify_certificate` | `bool`   | `null`                | Skip TLS verification (lab self-signed only). Null → env var.            |
| `vsys`                          | `string` | `"vsys1"`             | Virtual System for all objects/policies (standalone firewall).          |
| `trust_zone`                    | `string` | `"trust"`             | Internal/trusted zone name.                                              |
| `untrust_zone`                  | `string` | `"untrust"`           | External/untrusted zone name.                                            |
| `dmz_zone`                      | `string` | `"dmz"`               | DMZ zone name.                                                           |
| `internal_subnet`               | `string` | `"192.0.2.0/24"`      | Internal subnet (CIDR); source of outbound SNAT.                        |
| `admin_host`                    | `string` | `"192.0.2.10/32"`     | Trusted admin host (CIDR /32).                                           |
| `dmz_web_host`                  | `string` | `"198.51.100.10/32"`  | DMZ web server (CIDR /32); target of inbound DNAT.                      |
| `public_service_ip`             | `string` | `"203.0.113.10/32"`   | Public IP (CIDR /32) the inbound DNAT matches.                          |
| `custom_tcp_port`               | `number` | `8443`                | Destination TCP port for `svc-custom-tcp` (1–65535).                    |
| `custom_udp_port`               | `number` | `51820`               | Destination UDP port for `svc-custom-udp` (1–65535).                    |
| `egress_interface`              | `string` | `"ethernet1/1"`       | Untrust-side egress interface for outbound SNAT.                        |

🔒 = marked `sensitive`.

---

## Usage

```sh
# 1. Copy the example vars and edit them (or rely on env vars for secrets).
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars

# 2. Export your credentials (see "Secrets" above).
export PANOS_HOSTNAME="fw01.example.com"
export PANOS_API_KEY="your-real-api-key"

# 3. Initialize, review, and apply.
tofu init
tofu plan      # READ THE PLAN. Confirm rule ORDER and that deny-all is LAST.
tofu apply     # writes the CANDIDATE config — keep console access available!

# 4. COMMIT on the firewall to make the changes live (UI: Commit -> Commit,
#    or CLI: commit). tofu apply does NOT commit. See the COMMIT section above.
```

Useful outputs after apply (zone/object/service names and the ordered rule
names) are defined in `outputs.tf` — run `tofu output` to see them.

To remove everything this template created from the candidate config:

```sh
tofu destroy   # then COMMIT on the firewall to make the removal live
```

---

## Customizing

- **Attach a Security Profile Group:** uncomment `profile_setting = { group =
  ["..."] }` on a rule in `panos_security_policy.rulebase` (use a profile group
  that exists on the firewall).
- **Different applications/services:** edit the `applications` / `services` sets
  on each rule. `["application-default"]` uses each App-ID's standard ports.
- **Bind interfaces to zones:** add a `network = { layer3 = ["ethernet1/2"] }`
  block to the relevant `panos_zone` (test carefully — this moves interfaces).
- **Enable an interface / commit helper:** the layer-3 interface and the
  auto-commit `terraform_data` helper are commented out in `main.tf`; read their
  warnings before enabling.

---

## Notes on the provider

- Verified against `PaloAltoNetworks/panos` **`~> 2.0`** (v2.x). This is a
  **plugin-framework** provider: resources use **nested attribute** syntax with
  `=` (e.g. `location = { vsys = { name = "vsys1" } }`, `rules = [ { ... } ]`),
  **not** the legacy block syntax of the v1.x provider.
- `panos_security_policy` and `panos_nat_policy` each manage the **whole**
  rulebase via an ordered `rules` list — this is the deterministic way to
  control rule order.
- NAT rules match the **pre-NAT** packet; security rules match the **post-NAT**
  zone/address. That is why the inbound DNAT uses `destination_zone = untrust`
  while the matching security rule uses destination zone `dmz`.
- Field naming differs by object (verified): `panos_address` uses `tags`,
  `panos_address_group` uses `tag`; security-rule tags use `tag`; NAT
  `service` is a single string while security `services` is a set.

See [../../docs/enterprise-firewalls.md](../../docs/enterprise-firewalls.md) for
staging → activation, rule ordering, lockout avoidance, least-privilege API
accounts, brownfield import, and state-file sensitivity across PAN-OS, FortiOS,
and Cisco FMC.
