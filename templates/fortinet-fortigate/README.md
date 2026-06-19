# FortiGate (FortiOS REST API) Firewall Template

Manage a [Fortinet FortiGate](https://www.fortinet.com/products/next-generation-firewall)
next-generation firewall's policy as code using the
[`fortinetdev/fortios`](https://registry.terraform.io/providers/fortinetdev/fortios/latest)
provider and [OpenTofu](https://opentofu.org/). The provider talks to the
FortiGate **REST API** using an access token.

This template builds a small, realistic policy:

- **Address objects** — the internal LAN subnet (`LAN_SUBNET`) and a single DMZ host (`DMZ_HOST`).
- **An address group** (`INTERNAL_GRP`) bundling those objects.
- **A custom TCP service** (`APP_TCP_<port>`) for a published application port.
- **A VIP** (`APP_VIP`) doing **destination NAT / port forwarding** — external `IP:port` → internal server `IP:port`.
- **Firewall policies**, each with an **explicit `policyid`**:
  - **policyid 1** — `LAN-to-WAN-outbound`: LAN subnet → WAN, **source NAT enabled**, `logtraffic = all`.
  - **policyid 2** — `WAN-to-DMZ-app`: WAN → DMZ to the published VIP/service (the VIP performs the DNAT).
- **A static route** to a downstream network.
- **(Commented out)** a `fortios_system_interface` example with a lockout warning, and a `fortios_firewall_policy_move` example for deterministic ordering.

> This template is **production / advanced**. Read the ordering and lockout
> warnings below, and the shared
> [enterprise firewalls guide](../../docs/enterprise-firewalls.md), before you apply.

---

## ⚠️ RULE ORDERING — read before you apply

FortiGate evaluates firewall policies **top-down** and stops at the **first
match**. **OpenTofu/Terraform does NOT guarantee the runtime order** in which
these policies are placed on the device — the resource creation order does not
reliably equal the on-device match sequence. To keep ordering deterministic:

1. **Set an explicit, intentional `policyid` on every policy** (this template
   does: `1` then `2`). Number them so more-specific allows precede broader
   allows, and any deny sits exactly where you intend.
2. If exact on-device ordering must be asserted in state, use the provider's
   move/sort tooling:
   - **`fortios_firewall_policy_move`** — pins one policy `before`/`after`
     another (a schema-verified, commented example is in `main.tf`).
   - The provider guide
     [`fgt_policymove`](https://registry.terraform.io/providers/fortinetdev/fortios/latest/docs/guides/fgt_policymove)
     and the related **`fortios_firewall_security_policysort`** resource.

A more-permissive policy placed ahead of a more-specific one can **silently
shadow** it. Plan the `policyid` numbering deliberately.

---

## ⚠️ LOCKOUT WARNING — read before you apply

- This template does **not** change interface IPs or management access by
  default — the `fortios_system_interface` resource in `main.tf` is
  **commented out**. Editing an interface's `ip` or its `allowaccess`
  (`ping`/`https`/`ssh`/…) over the REST API can **cut off your own management
  path and lock you out** of the FortiGate.
- The inbound **WAN → DMZ** policy opens a path from the Internet. Keep its
  `srcaddr` and `service` tight in production (the example uses `all` source for
  illustration only).
- Always keep **console / out-of-band access** available, and **test changes
  from a second path first**.

---

## Prerequisites

1. **A running FortiGate** on **FortiOS 6.0–7.6** reachable over HTTPS.
2. **A REST API admin + token** (see below).
3. **OpenTofu >= 1.9.0** installed (`tofu version`).
4. The **interfaces** you reference (`wan_interface`, `lan_interface`,
   `dmz_interface`) already exist on the device.

### Create a REST API admin and token

1. Log into the FortiGate GUI.
2. Go to **System → Administrators → Create New → REST API Admin**.
3. Give it a name and assign an **administrator profile scoped to least
   privilege** (it needs write access to firewall policy/address/service/VIP and
   router static — not full super-admin in production).
4. Set **Trusted Hosts** to the **source IP/subnet** OpenTofu runs from. This
   restricts where the token can be used and is strongly recommended.
5. Save — the FortiGate generates an **API token shown only once**. Copy it
   immediately and store it securely; it becomes `FORTIOS_ACCESS_TOKEN`.

> **VDOM mode:** On a single-VDOM FortiGate the VDOM is **`root`** (the default
> in this template). On a multi-VDOM device, set `fortios_vdom` to the target
> VDOM, and make sure the REST API admin has access to that VDOM.

> **TLS:** Prefer a trusted certificate. If the device uses its factory
> self-signed cert (lab), you can set `FORTIOS_INSECURE=true` as a last resort,
> or point `FORTIOS_CA_CABUNDLE` at your private CA bundle (or set the
> `cabundlefile` provider argument; use `FORTIOS_CA_CACERT` / `cacert` for a
> single CA cert). Keep `insecure` **false** in production.

---

## Secrets via environment variables (recommended)

This template never hardcodes the token. Each auth variable defaults to `null`,
and the provider falls back to the matching environment variable when the
variable is null. Export them in your shell:

```sh
export FORTIOS_ACCESS_HOSTNAME="fw01.example.com"   # host or IP, no scheme
export FORTIOS_ACCESS_TOKEN="your-real-rest-api-token"
export FORTIOS_INSECURE="false"                     # "true" only for a self-signed lab
# Optional, for a private CA instead of insecure:
# export FORTIOS_CA_CABUNDLE="/path/to/ca.pem"   # CA bundle file (or cabundlefile in the provider block)
# export FORTIOS_CA_CACERT="/path/to/ca.pem"     # alternatively, a single CA cert (cacert arg)
```

| Variable           | Environment variable        | Notes                                  |
| ------------------ | --------------------------- | -------------------------------------- |
| `fortios_hostname` | `FORTIOS_ACCESS_HOSTNAME`   | Management host/IP, no `https://`      |
| `fortios_token`    | `FORTIOS_ACCESS_TOKEN`      | 🔒 sensitive — the REST API token      |
| `fortios_insecure` | `FORTIOS_INSECURE`          | Skip TLS verify (last resort, lab)     |
| `fortios_vdom`     | *(none — set via tfvars)*   | VDOM name; default `root`              |

You may instead place non-secret values in `terraform.tfvars`, but **do not put
the API token in a committed file**.

---

## Variables

| Variable               | Type     | Default            | Description                                                        |
| ---------------------- | -------- | ------------------ | ------------------------------------------------------------------ |
| `fortios_hostname`     | `string` | `null`             | FortiGate host/IP (no scheme). Null → `FORTIOS_ACCESS_HOSTNAME`.   |
| `fortios_token`        | `string` 🔒 | `null`          | REST API token. Null → `FORTIOS_ACCESS_TOKEN`.                     |
| `fortios_insecure`     | `bool`   | `null`             | Skip TLS verification (last resort). Null → `FORTIOS_INSECURE`.    |
| `fortios_vdom`         | `string` | `"root"`           | VDOM to manage.                                                    |
| `wan_interface`        | `string` | `"wan1"`           | Egress/untrusted (WAN) interface name.                            |
| `lan_interface`        | `string` | `"port2"`          | Internal/trusted (LAN) interface name.                            |
| `dmz_interface`        | `string` | `"port3"`          | DMZ interface name (where the published server lives).            |
| `lan_subnet`           | `string` | `"192.0.2.0/24"`   | Internal LAN subnet (CIDR).                                       |
| `dmz_host_ip`          | `string` | `"198.51.100.10"`  | DMZ server host IP (single IPv4).                                 |
| `vip_external_ip`      | `string` | `"203.0.113.10"`   | Public/external IP clients hit (VIP external address).           |
| `vip_external_port`    | `number` | `443`              | External listening + published (pre-NAT) port the inbound policy matches (1–65535). |
| `vip_mapped_ip`        | `string` | `"198.51.100.10"`  | Internal IP the VIP forwards to.                                 |
| `vip_mapped_port`      | `number` | `8443`             | Internal port the VIP forwards to (1–65535).                     |
| `static_route_dst`     | `string` | `"203.0.113.0/24"` | Destination network for the example static route (CIDR).         |
| `static_route_gateway` | `string` | `"192.0.2.1"`      | Next-hop gateway IP for the static route.                        |

🔒 = marked `sensitive`.

> **Interface names** are the FortiGate **system names** (e.g. `wan1`, `port2`,
> `internal`, or a configured alias) and must already exist on the device.

> **CIDR → FortiGate format:** FortiGate stores address `subnet` and route `dst`
> as space-separated `"addr netmask"` (e.g. `192.0.2.0 255.255.255.0`). This
> template keeps the variables in friendly **CIDR** and converts them in
> `main.tf` (see the `locals` block), so you supply CIDR everywhere.

---

## Usage

```sh
# 1. Copy the example vars and edit them (or rely on env vars for the token).
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars

# 2. Export your FortiGate connection + token (see "Secrets" above).
export FORTIOS_ACCESS_HOSTNAME="fw01.example.com"
export FORTIOS_ACCESS_TOKEN="your-real-rest-api-token"

# 3. Initialize, review, and apply.
tofu init
tofu plan
tofu apply
```

> **REST API = immediate, no separate commit step.** Unlike Panorama/FMC
> (stage → commit/deploy), FortiGate's REST API changes take effect on `apply`
> with **no separate activation**. There is no "draft" to roll back from — plan
> carefully, apply during a change window, and keep out-of-band access ready.
> See the shared [enterprise firewalls guide](../../docs/enterprise-firewalls.md)
> for staging vs. activation models across platforms.

Useful identifiers after apply (policy ids/names, address/VIP names, route
seq_num) are defined in `outputs.tf` — run `tofu output` to see them.

To remove everything this template created:

```sh
tofu destroy
```

---

## Customizing

- **Least privilege:** tighten `srcaddr`/`dstaddr`/`service` away from `"all"`
  on both policies (e.g. point the outbound service at HTTP/HTTPS or the custom
  app service; restrict the inbound `srcaddr` to known networks).
- **More objects/policies:** copy the existing `fortios_firewall_address`,
  `fortios_firewall_policy`, etc. blocks as a starting point — and assign each
  new policy a **deliberate `policyid`** (see RULE ORDERING).
- **Enforce on-device order:** uncomment the `fortios_firewall_policy_move`
  example in `main.tf`.
- **Interface changes:** the `fortios_system_interface` block is commented out
  on purpose — read the lockout warning before enabling it.

---

## Notes on the provider

- Verified against `fortinetdev/fortios` `~> 1.24` (latest 1.24.1).
- This provider uses **legacy nested-block** syntax (no `=` before the brace):
  `srcintf { name = "..." }`, `member { name = "..." }`,
  `mappedip { range = "..." }`.
- `fortios_firewall_policy` enums used here:
  `action` ∈ `accept`/`deny`/`ipsec`; `logtraffic` ∈ `all`/`utm`/`disable`;
  `nat` ∈ `enable`/`disable`; `status` ∈ `enable`/`disable`.
- `fortios_firewall_vip` destination NAT uses `type = "static-nat"`,
  `portforward = "enable"`, `extip`/`extport` (external) and a `mappedip` block
  + `mappedport` (internal).
- `fortios_router_static` is keyed by `seq_num`; `dst` is `"addr netmask"`.

---

## See also

- Shared cross-platform operational guide:
  **[../../docs/enterprise-firewalls.md](../../docs/enterprise-firewalls.md)**
  (staging → activation, rule ordering, lockout avoidance, least-privilege API
  roles, brownfield import, and state-file sensitivity).
