# OPNsense Firewall Appliance Template

Manage an [OPNsense](https://opnsense.org/) firewall's policy as code using the
[`browningluke/opnsense`](https://registry.terraform.io/providers/browningluke/opnsense/latest)
provider and [OpenTofu](https://opentofu.org/).

This template creates a small, **default-deny** starter policy on the LAN interface:

- A **host alias** (`TrustedAdmins`) for the host/network allowed to manage the firewall.
- A **port alias** (`AdminPorts`) for your management ports (SSH 22, HTTPS 443 by default).
- A **port alias** (`WebPorts`) for outbound web ports (HTTP 80, HTTPS 443).
- A **pass rule** allowing `TrustedAdmins` to reach the firewall's management ports on the LAN interface (`sequence` 10).
- A **pass rule** allowing LAN clients to reach the web (HTTP/HTTPS) outbound — stateful, so replies are auto-allowed (`sequence` 20).
- A **terminal block rule** on the LAN interface (`sequence` 9999, `quick`) that drops everything the pass rules above did not explicitly allow — this is what makes the policy genuinely **default-deny**.
- An **optional local DNS A record** (Unbound host override) for `firewall.example.com`.

> **Default-deny scope:** OPNsense already blocks unsolicited **WAN inbound**
> traffic implicitly. The block rule this template adds makes the **LAN**
> interface default-deny too, instead of leaving the built-in "Default allow LAN
> to any" rule fully permissive. Because our block rule is `quick` and has a high
> `sequence`, it evaluates after the pass rules and before the built-in rule, so
> only explicitly allowed admin/web traffic passes. The built-in
> "Default allow LAN to any" rule is **not** removed by this template; if you
> want to be certain, disable it under **Firewall → Rules → LAN** after applying.

> All **pass** rules created here are **stateful** (`stateful_firewall.type = "keep"`).
> That means reply traffic for an allowed connection is permitted automatically
> — you do **not** need a separate "established/related" rule the way you would
> on a stateless device. (The terminal block rule is not stateful — it simply
> drops unmatched traffic.)

---

## ⚠️ LOCKOUT WARNING — read before you apply

These rules **add to** your existing ruleset; they do not remove OPNsense's
built-in anti-lockout rule. This template installs a **terminal default-deny
block rule** on the LAN interface, so admin access depends on the admin pass
rule (`sequence` 10) matching **first**. Because of that:

- Make sure the machine you manage OPNsense from is included in **`admin_source`**
  before you `tofu apply`.
- If you later **tighten** `admin_source` (or disable the GUI anti-lockout rule)
  and your own IP is not covered, the terminal block rule can **lock you out** of
  the web UI and SSH.
- Always keep **console / physical (or out-of-band) access** available, and test
  changes from a second path first.

---

## Prerequisites

1. **A running OPNsense firewall** reachable over HTTPS.
2. **The OPNsense API is enabled** (it is part of the core web/API service — no
   plugin needed) and you can reach it at `https://<your-opnsense>/api`.
3. **An API key + secret** for a user with permission to manage firewall
   aliases, rules, and (if you use the DNS record) Unbound.
4. **OpenTofu >= 1.9.0** installed (`tofu version`).

### Create an API key and secret in OPNsense

1. Log into the OPNsense web UI.
2. Go to **System → Access → Users**, and open (or create) the user you want the
   API to act as. Give that user the privileges it needs (for a lab, an admin
   user works; for production, scope it down).
3. In that user's page, find **API keys** and click **➕ (Add)**.
4. OPNsense generates a **key** and a **secret** and downloads them as a small
   text file (`apikey.txt`) containing `key=...` and `secret=...`. **The secret
   is shown only once** — save it securely.
5. Use the `key` as `OPNSENSE_API_KEY` and the `secret` as `OPNSENSE_API_SECRET`.

> If your OPNsense uses a self-signed TLS certificate (common in a lab), set
> `OPNSENSE_ALLOW_INSECURE=true` (or `opn_allow_insecure = true`). Prefer a
> proper certificate in production and keep this `false`.

---

## Secrets via environment variables (recommended)

This template never hardcodes secrets. Each auth variable defaults to `null`,
and the provider falls back to the matching environment variable when the
variable is null. Export them in your shell:

```sh
export OPNSENSE_URI="https://opnsense.example.com"
export OPNSENSE_API_KEY="your-real-key"
export OPNSENSE_API_SECRET="your-real-secret"
export OPNSENSE_ALLOW_INSECURE="false"   # "true" only for a self-signed lab cert
```

| Variable             | Environment variable      | Notes                              |
| -------------------- | ------------------------- | ---------------------------------- |
| `opn_uri`            | `OPNSENSE_URI`            | API base URL                       |
| `opn_api_key`        | `OPNSENSE_API_KEY`        | sensitive                          |
| `opn_api_secret`     | `OPNSENSE_API_SECRET`     | sensitive                          |
| `opn_allow_insecure` | `OPNSENSE_ALLOW_INSECURE` | skip TLS verify (lab self-signed)  |

You may instead place non-secret values in `terraform.tfvars`, but **do not put
the API secret in a committed file**.

---

## Variables

| Variable             | Type           | Default            | Description                                                                 |
| -------------------- | -------------- | ------------------ | --------------------------------------------------------------------------- |
| `opn_uri`            | `string`       | `null`             | OPNsense API base URL, e.g. `https://opnsense.example.com`. Null → env var. |
| `opn_api_key`        | `string` 🔒    | `null`             | API key. Null → `OPNSENSE_API_KEY`.                                         |
| `opn_api_secret`     | `string` 🔒    | `null`             | API secret. Null → `OPNSENSE_API_SECRET`.                                   |
| `opn_allow_insecure` | `bool`         | `null`             | Skip TLS verification (lab self-signed certs only). Null → `OPNSENSE_ALLOW_INSECURE`. |
| `lan_interface`      | `string`       | `"lan"`            | Internal OPNsense interface name for the LAN-side admin rules.              |
| `wan_interface`      | `string`       | `"wan"`            | Internal OPNsense interface name for the WAN/uplink side.                   |
| `admin_source`       | `string`       | `"192.0.2.0/24"`   | Trusted admin host/network in CIDR, e.g. `192.0.2.10/32` or `192.0.2.0/24`. |
| `admin_ports`        | `list(string)` | `["22","443"]`     | Management ports the admin source may reach. Ports or ranges like `8000:8100`. |

🔒 = marked `sensitive`.

> **Interface names:** use the *internal* OPNsense name (`lan`, `wan`, `opt1`,
> `opt2`, …), **not** the human-readable description shown in the GUI. You can
> see the internal names under **Interfaces → Assignments**.

---

## Usage

```sh
# 1. Copy the example vars and edit them (or rely on env vars for secrets).
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars

# 2. Export your API credentials (see "Secrets" above).
export OPNSENSE_URI="https://opnsense.example.com"
export OPNSENSE_API_KEY="your-real-key"
export OPNSENSE_API_SECRET="your-real-secret"

# 3. Initialize, review, and apply.
tofu init
tofu plan
tofu apply
```

Useful outputs after apply (alias names and resource UUIDs) are defined in
`outputs.tf` — run `tofu output` to see them.

To remove everything this template created:

```sh
tofu destroy
```

---

## Customizing

- **Lock management to the firewall only:** in `main.tf`, set the
  `destination.net` of the `admin_to_firewall` rule to your firewall's LAN IP
  instead of `"any"`.
- **Different management ports:** change `admin_ports` (e.g. add a custom SSH
  port, or remove `443` if you manage only via SSH).
- **No local DNS:** delete the `opnsense_unbound_host_override.firewall_record`
  resource and its output if you don't run Unbound on this firewall.
- **More aliases/rules:** copy the existing `opnsense_firewall_alias` /
  `opnsense_firewall_filter` blocks as a starting point.

---

## Notes on the provider

- Verified against `browningluke/opnsense` `~> 0.24.0`.
- The `opnsense_firewall_filter` resource uses **nested attribute** syntax
  (`interface = { ... }`, `filter = { ... }`, `source = { ... }`), not the older
  block syntax — note the `=` signs.
- `filter.protocol` is a single value (e.g. `"TCP"`, `"UDP"`, `"TCP/UDP"`,
  `"ICMP"`, `"any"`). To match multiple ports in one TCP rule we use a **port
  alias** (`AdminPorts` / `WebPorts`) referenced by name in `destination.port`.
- `opnsense_firewall_alias.type` accepts: `host`, `network`, `port`, `url`,
  `urltable`, `urljson`, `geoip`, `networkgroup`, `mac`, `asn`, `dynipv6host`,
  `authgroup`, `internal`, `external`.
- `opnsense_unbound_host_override.type` accepts `A`, `AAAA`, `MX` (default `A`).
```
