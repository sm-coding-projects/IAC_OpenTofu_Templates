# Cisco Firepower (FTD) via FMC / cdFMC

This OpenTofu template manages **Cisco Firepower Threat Defense (FTD)** as code
**through a Firepower Management Center** — self-hosted **FMC**, **cloud-delivered
FMC (cdFMC)**, or **Security Cloud Control (SCC)** — using the
[`CiscoDevNet/fmc`](https://registry.terraform.io/providers/CiscoDevNet/fmc/latest/docs)
provider (v2.x, plugin-framework / nested-attribute syntax).

You do **not** talk to the FTD directly. You stage **objects → policy → rules**
on the manager, then **deploy** them to the FTD. It:

- Resolves the managed **FTD device** and three **security zones** by name
  (data sources — no hardcoded UUIDs).
- Creates **network objects** (`net-inside`, `net-dmz`), a **host object**
  (`host-dmz-app`), and a **network group** (`grp-internal`).
- Creates a **custom port object** (`port-app`, e.g. TCP/8443) and a
  **port group** (`grp-app-ports`).
- Creates an **access control policy** (`tofu-edge-acp`) with a secure
  `BLOCK` **default action**.
- Adds an **ordered** access-rule list: (1) inside → DMZ on the app port to the
  DMZ server, (2) inside → outside web (HTTP/HTTPS), and relies on the default
  action to deny everything else.
- Creates an **optional NAT policy** shell (`tofu-edge-nat`) you can build on.
- Optionally **deploys** the staged changes to the FTD (opt-in).

It is meant for enterprise/SMB operators who want reviewable, repeatable
firewall configuration in code.

> For the cross-platform operational detail this template relies on —
> staging→activation, rule ordering, lockout avoidance, least-privilege API
> accounts, brownfield/import, and state sensitivity — see the shared guide:
> [../../docs/enterprise-firewalls.md](../../docs/enterprise-firewalls.md).

---

## ⚠️ DEPLOY + ORDERING + LOCKOUT WARNING — read before you apply

**Staging vs activation.** `tofu apply` only **stages** objects, the policy, and
rules on the **FMC**. They are **inert** until you **deploy** them to the FTD.
This template's deploy step (`fmc_device_deploy`) is **opt-in** via
`enable_deploy` (default `false`). A deploy **briefly affects the data plane**
(policy push / Snort restart) and can drop in-flight sessions.

**Rule ordering (first-match wins).** `fmc_access_rules` manages **one ordered
`items` list** — the **order of the list is the order rules are evaluated**. A
broad allow/block placed above a narrower rule will **shadow** it. Put specific
rules first. Unmatched traffic hits the policy **default action** (`BLOCK`).

**Lockout / before you deploy:**

1. **Assign the access control policy to the device** in FMC
   (*Policies → Access Control →* assign `tofu-edge-acp` to your device). A
   deploy only pushes a policy that is **assigned** to the device.
2. **Review `tofu plan` and the FMC deployment preview** before flipping
   `enable_deploy = true`.
3. **Keep out-of-band access** (console / management IP) to the FTD while you
   deploy, in case a push goes wrong.
4. **Management/interface access is out of scope.** This template does not
   change interface IPs or device management access lists — the easiest ways to
   lock yourself out. If you add them later, comment them out by default and
   gate them behind an explicit opt-in (see the note in `main.tf` section 8b).

---

## Prerequisites

- **OpenTofu >= 1.9.0** installed (`tofu version`).
- A reachable **FMC / cdFMC / SCC** with the **REST API enabled**
  (self-hosted FMC: *System → Configuration → REST API Preferences → Enable
  REST API*).
- A supported **FMC/FTD software version** for the `CiscoDevNet/fmc` 2.x
  provider (recent FMC 7.x and matching FTD). Check the provider's release notes
  for the exact compatibility matrix for your version.
- The **FTD device already ONBOARDED** to the FMC (visible under
  *Devices → Device Management*), with the **security zones** referenced here
  already created on its interfaces.
- A **dedicated API user** with an appropriate **RBAC role** (least privilege —
  enough to manage objects, the access policy, NAT, and to deploy; not a global
  Administrator if you can avoid it). See the shared guide for guidance.

---

## Self-hosted FMC vs cdFMC / SCC

The provider **auto-detects** the manager type from the credentials you give it:

| Manager type        | Set these                                  |
| ------------------- | ------------------------------------------ |
| **Self-hosted FMC** | `fmc_url` + `fmc_username` + `fmc_password` |
| **cdFMC / SCC**     | `fmc_url` + `fmc_token`                      |

Use **one** style — do not set username/password **and** token.

---

## Secrets via environment variables

Auth variables default to `null`. When a provider argument is `null`, the
provider reads the matching environment variable. Export these in your shell
(never commit them):

```sh
# --- Self-hosted FMC: username/password auth ---
export FMC_URL="https://fmc.example.com"
export FMC_USERNAME="apiuser"
export FMC_PASSWORD="your-strong-password"

# --- OR cdFMC / SCC: token auth ---
# export FMC_URL="https://your-tenant.app.us.cdo.cisco.com"
# export FMC_TOKEN="your-cdfmc-or-scc-api-token"

# Production: enforce TLS verification (provider DEFAULTS to insecure=true).
export FMC_INSECURE="false"
```

| Provider argument | Variable          | Environment variable |
| ----------------- | ----------------- | -------------------- |
| `url`             | `fmc_url`         | `FMC_URL`            |
| `username`        | `fmc_username`    | `FMC_USERNAME`       |
| `password`        | `fmc_password`    | `FMC_PASSWORD`       |
| `token`           | `fmc_token`       | `FMC_TOKEN`          |
| `insecure`        | `fmc_insecure`    | `FMC_INSECURE`       |
| `req_timeout`     | `fmc_req_timeout` | `FMC_REQTIMEOUT`     |
| `retries`         | `fmc_retries`     | `FMC_RETRIES`        |

> **TLS note:** the `CiscoDevNet/fmc` provider **defaults `insecure` to `true`**
> (it skips TLS verification). For production, set `fmc_insecure = false`
> (or `FMC_INSECURE=false`) and present a **CA-trusted certificate** on the FMC.

---

## Variables

| Variable                | Type   | Default                  | Description                                                                                  |
| ----------------------- | ------ | ------------------------ | -------------------------------------------------------------------------------------------- |
| `fmc_url`               | string | `null`                   | FMC/cdFMC/SCC base URL. Falls back to `FMC_URL`.                                              |
| `fmc_username`          | string | `null`                   | Self-hosted FMC API username. Falls back to `FMC_USERNAME`.                                   |
| `fmc_password`          | string | `null` (sensitive)       | Self-hosted FMC API password. Falls back to `FMC_PASSWORD`.                                   |
| `fmc_token`             | string | `null` (sensitive)       | cdFMC/SCC API token. Falls back to `FMC_TOKEN`.                                               |
| `fmc_insecure`          | bool   | `null`                   | Skip TLS verification. **Provider defaults to true**; set `false` in prod. Falls back to `FMC_INSECURE`. |
| `fmc_req_timeout`       | string | `null`                   | Per-request API timeout (e.g. `"60s"`). Falls back to `FMC_REQTIMEOUT`.                       |
| `fmc_retries`           | number | `null`                   | API retry count (0–10). Falls back to `FMC_RETRIES` (provider default 3).                     |
| `device_name`           | string | _(required)_             | FTD device name in FMC (must be onboarded).                                                   |
| `inside_zone_name`      | string | `inside_zone`            | Inside/trusted security zone name (resolved to an ID).                                        |
| `outside_zone_name`     | string | `outside_zone`           | Outside/Internet security zone name (resolved to an ID).                                      |
| `dmz_zone_name`         | string | `dmz_zone`               | DMZ security zone name (resolved to an ID).                                                   |
| `inside_subnet_cidr`    | string | `192.0.2.0/24`           | Inside subnet; creates `net-inside`. Validated as a CIDR.                                     |
| `dmz_subnet_cidr`       | string | `198.51.100.0/24`        | DMZ subnet; creates `net-dmz`. Validated as a CIDR.                                           |
| `dmz_server_ip`         | string | `198.51.100.10`          | DMZ server IP; creates `host-dmz-app`. Validated as an IPv4.                                  |
| `app_port_protocol`     | string | `TCP`                    | Custom port protocol. `TCP` or `UDP`.                                                         |
| `app_port_number`       | number | `8443`                   | Custom port number (1–65535).                                                                 |
| `access_policy_name`    | string | `tofu-edge-acp`          | Access control policy name.                                                                   |
| `default_action`        | string | `BLOCK`                  | Default action for unmatched traffic. One of `BLOCK`, `TRUST`, `PERMIT`, `NETWORK_DISCOVERY`, `INHERIT_FROM_PARENT`. |
| `enable_deploy`         | bool   | `false`                  | Opt-in: push staged changes to the FTD via `fmc_device_deploy`.                               |
| `deployment_note`       | string | _(see variables.tf)_     | Note attached to the deploy job.                                                              |
| `deploy_ignore_warning` | bool   | `false`                  | Proceed despite non-blocking FMC deployment warnings.                                         |

---

## Run

```sh
# 1. Copy and edit the example variables (non-secrets).
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars            # set device_name, zone names, subnets, ...

# 2. Export your secrets (see "Secrets via environment variables" above).
export FMC_URL="https://fmc.example.com"
export FMC_USERNAME="apiuser"
export FMC_PASSWORD="..."
export FMC_INSECURE="false"         # production: enforce TLS verification

# 3. Initialize and review. This STAGES changes on the FMC only.
tofu init
tofu plan                           # READ THE PLAN. Confirm rule ORDER.
tofu apply                          # creates objects/policy/rules on the FMC

# 4. In FMC, ASSIGN the access control policy (tofu-edge-acp) to the device.

# 5. Deploy to the FTD (activates the changes; briefly affects the data plane).
#    Flip the toggle, then apply again:
#      enable_deploy = true   (in terraform.tfvars)
tofu apply
```

To remove everything this template created:

```sh
tofu destroy
```

> **Tip:** removing the objects/policy from the FMC does **not** un-deploy them
> from a device that already has them assigned and deployed — re-deploy after a
> `destroy`, or unassign the policy in FMC first. See the shared guide for the
> full brownfield/import and teardown notes.

---

## Outputs

| Output                     | Description                                                            |
| -------------------------- | --------------------------------------------------------------------- |
| `device_id`                | Resolved UUID of the managed FTD device.                              |
| `security_zone_ids`        | Resolved UUIDs of the inside/outside/dmz zones.                       |
| `network_object_ids`       | Names → IDs of the created network objects.                           |
| `host_object_id`           | Name and ID of the DMZ server host object.                           |
| `network_group`            | Name and ID of the internal network group.                          |
| `port_object`              | Name and ID of the custom application port object.                    |
| `port_group`               | Name and ID of the application port group.                            |
| `access_control_policy_id` | ID of the access control policy.                                      |
| `access_rule_names`        | Access rule names in evaluation order (first match wins).             |
| `nat_policy_id`            | ID of the optional NAT policy shell.                                  |
| `deploy_status`            | Whether a deploy was triggered and, if so, the deploy job ID.        |

---

## Customizing

- **Add/reorder rules:** edit the `items` list in `main.tf` (section 7).
  Remember: **list order = rule order** (first match wins). Put specific rules
  above broad ones.
- **Reference the network group or port group in a rule:** use
  `source_network_objects = [{ id = fmc_network_group.internal.id, type = "NetworkGroup" }]`
  or `destination_port_objects = [{ id = fmc_port_group.app.id }]`.
- **Turn on NAT:** set `manage_rules = true` on `fmc_ftd_nat_policy.this`,
  uncomment the `manual_nat_rules` example, point it at real object IDs, assign
  the NAT policy to the device in FMC, and deploy.
- **Production TLS:** set `fmc_insecure = false` and trust the FMC's CA.
- **Brownfield (existing objects/policy):** import them into state rather than
  recreating — see [../../docs/enterprise-firewalls.md](../../docs/enterprise-firewalls.md).
