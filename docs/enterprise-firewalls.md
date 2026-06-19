# Enterprise NGFW Operations Guide (PAN-OS, FortiGate/FortiOS, Cisco Firepower/FMC)

This is the **shared, cross-platform operational guide** for the three
enterprise Next-Generation-Firewall (NGFW) templates in this repo:

- `../templates/paloalto-panos/README.md` — Palo Alto Networks **PAN-OS** /
  Panorama (`PaloAltoNetworks/panos` `~> 2.0`)
- `../templates/fortinet-fortigate/README.md` — Fortinet **FortiGate / FortiOS**
  (`fortinetdev/fortios` `~> 1.24`)
- `../templates/cisco-firepower-fmc/README.md` — Cisco **Firepower Threat Defense
  (FTD)** managed through **FMC / cdFMC / Security Cloud Control**
  (`CiscoDevNet/fmc` `~> 2.4`)

> These templates manage **production security devices**. A single careless
> `tofu apply` can drop your own management session, block production traffic,
> or silently stage a change that activates later at the worst moment. Read
> sections **1 (Staging → Activation)**, **2 (Rule ordering)**, and
> **3 (Lockout safety)** before your first apply on any device that matters.
>
> Each NGFW behaves **differently** at apply time — most importantly, FortiGate
> changes go **live immediately**, PAN-OS changes are **staged in a candidate
> config until you commit out-of-band**, and FMC changes are **inert until you
> deploy**. Do not assume one platform's behaviour carries over to another.

---

## Table of contents

1. [Staging → activation model per platform (what `tofu apply` actually does)](#1-staging--activation-model-per-platform-what-tofu-apply-actually-does)
   - [PAN-OS: candidate config + out-of-band commit](#pan-os-candidate-config--out-of-band-commit)
   - [FortiGate/FortiOS: direct REST apply (LIVE immediately)](#fortigatefortios-direct-rest-apply-live-immediately)
   - [Cisco FMC: stage-then-deploy](#cisco-fmc-stage-then-deploy)
   - [Cheat sheet](#staging-cheat-sheet)
2. [Rule ordering — first-match is semantic](#2-rule-ordering--first-match-is-semantic)
   - [PAN-OS — single ordered rulebase resource](#pan-os--single-ordered-rulebase-resource)
   - [FortiGate — Terraform does NOT guarantee runtime order](#fortigate--terraform-does-not-guarantee-runtime-order)
   - [FMC — ordered items list](#fmc--ordered-items-list)
3. [Lockout safety](#3-lockout-safety)
4. [Least-privilege API access](#4-least-privilege-api-access)
5. [Brownfield / importing existing config](#5-brownfield--importing-existing-config)
6. [State sensitivity](#6-state-sensitivity)
7. [Version compatibility](#7-version-compatibility)
8. [See also](#8-see-also)

---

## 1. Staging → activation model per platform (what `tofu apply` actually does)

The most important — and most surprising — difference between these three
platforms is **when a change written by `tofu apply` actually starts affecting
traffic**. "Apply succeeded" does **not** mean the same thing on each platform.

### PAN-OS: candidate config + out-of-band commit

PAN-OS firewalls (and Panorama) maintain **two** configurations:

- the **running config** — what the dataplane actually enforces right now, and
- the **candidate config** — a staging area you edit; nothing in it is enforced
  until you **commit**.

The `PaloAltoNetworks/panos` v2 provider writes to the **candidate config** over
the XML/REST API. Therefore:

- **`tofu apply` writes your zones, addresses, services, security/NAT rules into
  the candidate config. It does NOT make them live.** Until you commit, the
  dataplane keeps enforcing the previous running config.
- A clean `tofu apply` followed by *no commit* means your change is staged
  and invisible to traffic — easy to forget, and a real foot-gun in incident
  response ("I applied the fix, why isn't it working?").
- Conversely, if **someone else** has uncommitted candidate changes, your commit
  will activate **their** work too. Commit only when the candidate is clean, or
  use a partial/admin-scoped commit.

**There is no commit resource and no commit data source in the v2 provider**
(verified against `PaloAltoNetworks/panos` 2.0.12 — neither `panos_commit` nor a
commit data source exists). Committing is **out-of-band** by design. Recommended
options, in order of preference for production:

1. **Reviewed pipeline / change window:** after `tofu apply`, a human (or a
   gated CI step) reviews the candidate diff in the PAN-OS UI
   (**Commit → Preview Changes**) and commits there or via the CLI
   (`commit`). This keeps a human in the loop for the moment traffic changes.
2. **PAN-OS UI / CLI commit** by the operator, immediately after apply, for
   smaller environments.
3. **Optional, advanced, OFF by default — auto-commit on apply.** The PAN-OS
   template ships a **commented-out** `terraform_data` (or `null_resource`)
   with a `local-exec` provisioner that calls the commit API, e.g.:

   ```sh
   curl -k -g "https://${PANOS_HOSTNAME}/api/?type=commit&cmd=<commit></commit>&key=${PANOS_API_KEY}"
   ```

   This is **intentionally disabled**. Auto-committing on every apply means a
   `tofu apply` immediately rewrites the production dataplane with no human
   preview, can activate **unrelated** pending candidate changes, and turns a
   trivial typo into an outage. Enable it only for lab/CI sandboxes, or behind a
   strict manual-approval gate.

> **Panorama note:** with a Panorama-managed firewall you commit to Panorama
> **and then push** to the managed device/device-group — two distinct steps.
> The template's `location = { device_group = { ... } }` alternative writes to a
> device group; that still requires a Panorama commit **and** a push-to-device
> before traffic is affected.

### FortiGate/FortiOS: direct REST apply (LIVE immediately)

FortiOS has **no candidate/commit model**. The `fortinetdev/fortios` provider
writes directly to the running configuration over the REST API.

- **`tofu apply` changes the live FortiGate configuration immediately.** A new
  `fortios_firewall_policy` with `action = "deny"`, a changed `fortios_firewall_vip`,
  or a touched `fortios_system_interface` takes effect the moment apply
  succeeds — there is no staging buffer and no second "activate" step.
- This makes FortiGate the **least forgiving** of the three at apply time.
  Treat every `tofu apply` against a FortiGate as a live production change:
  run `tofu plan`, read it line by line, and apply inside a change window.
- There is no automatic rollback. `tofu destroy`/revert re-issues API calls;
  it does not restore a prior snapshot. Keep an independent FortiGate config
  backup (`execute backup config ...`) before non-trivial applies.

> Because changes are live and order is **not** guaranteed by Terraform alone
> (see §2), FortiGate needs the most discipline of the three: explicit
> `policyid`s, ordering control, and small applies.

### Cisco FMC: stage-then-deploy

Cisco Firepower is "firewall as code" via the **management plane**: you manage
**FTD** devices *through* an **FMC** (self-hosted), **cdFMC**, or **Security
Cloud Control**. The `CiscoDevNet/fmc` provider talks to that manager, not to
the FTD directly. FMC has an explicit **stage → deploy** model:

- **`tofu apply` writes objects, access policies and rules into FMC's pending
  (staged) configuration. It does NOT push anything to the FTD dataplane.**
  Created `fmc_network`/`fmc_host`/`fmc_port` objects, the
  `fmc_access_control_policy`, and the `fmc_access_rules` items are saved in FMC
  but **inert** on the firewall until deployed.
- Activation happens through the **`fmc_device_deploy`** resource (or a manual
  *Deploy* in the FMC UI). Confirmed arguments:
  - `device_id_list` *(required, list of device UUIDs)* — the FTDs to deploy to.
    **Do not hardcode UUIDs**; resolve them with a `data "fmc_device"` lookup
    and reference `data.fmc_device.<name>.id`.
  - `ignore_warning` *(optional, bool)* — proceed past deploy warnings.
  - `deployment_note` *(optional, string)* — audit note.
  - `domain` *(optional, string)* — FMC domain name.
  - `version` *(optional, string)* — target version as a unix-ms timestamp;
    omit to deploy the latest staged version.
- **Deploy briefly affects the data plane.** Pushing a policy can momentarily
  interrupt traffic on the FTD (the access control policy is recompiled and
  reloaded). Deploy in a change window, not casually.
- The access control policy must be **assigned to the device** in FMC for a
  deploy to actually push it. Creating rules without assigning the policy means
  deploy pushes nothing to that FTD.

> **Prerequisites:** the FMC **REST API must be enabled**, and the FTD must
> already be **onboarded** to the FMC. Terraform manages config *through* FMC;
> it does not onboard devices.

### Staging cheat sheet

| Platform   | What `tofu apply` writes        | Live immediately? | How it goes live                                  |
| ---------- | ------------------------------- | ----------------- | ------------------------------------------------- |
| PAN-OS     | **candidate** config            | **No**            | Out-of-band **commit** (UI/CLI/pipeline; no commit resource exists) |
| FortiGate  | **running** config (direct)     | **Yes — instantly** | Nothing else — apply *is* activation              |
| Cisco FMC  | **staged** FMC config           | **No**            | `fmc_device_deploy` (or UI *Deploy*) — briefly affects the dataplane |

---

## 2. Rule ordering — first-match is semantic

On all three platforms, firewall rules are evaluated **top-down, first-match**:
the **first** rule whose conditions match decides the verdict, and later rules
never see that traffic. **Order is part of the policy's meaning.** A correct set
of rules in the wrong order is a wrong policy — e.g. a broad allow placed above
a specific deny silently defeats the deny.

General rule of thumb for all three: most-specific / highest-priority rules
first, broad rules last, and a clear terminal default at the bottom.

### PAN-OS — single ordered rulebase resource

These templates use the **single whole-rulebase** resource
**`panos_security_policy`** (and `panos_nat_policy` for NAT), which holds the
entire ordered rulebase as a list:

```hcl
rules = [
  { name = "admin-access"      # evaluated 1st
    # ...
  },
  { name = "web-outbound"      # evaluated 2nd
    # ...
  },
  { name = "default-deny"      # evaluated last
    # ...
  },
]
```

**List order = evaluation order**, deterministically. This is exactly why the
templates use the single-resource form rather than many independent rule
resources: it gives you reproducible, reviewable ordering in one place. Reorder
by moving items within the list. (PAN-OS also offers a `panos_security_policy_rules`
variant; the templates deliberately use the single `panos_security_policy`
rulebase resource for deterministic ordering.)

### FortiGate — Terraform does NOT guarantee runtime order

> **Critical:** with `fortinetdev/fortios`, the order in which you write
> `fortios_firewall_policy` resources in HCL does **not** reliably determine
> their runtime order on the FortiGate. Terraform may create them in parallel /
> arbitrary order, and FortiGate enforces by its **internal sequence**, not by
> `policyid` value.

Recommended pattern (apply **all** of these):

1. **Set an explicit `policyid` on every `fortios_firewall_policy`.** Never let
   it auto-assign. Stable IDs are what every ordering tool below references.
2. **Enforce order with a dedicated resource.** Two provider options:
   - **`fortios_firewall_security_policysort`** — sorts the live policy table.
     Args: `sortby` (`policyid` | `name`), `sortdirection`
     (`ascending` | `descending`), plus `force_recreate` (change this value to
     re-trigger a sort after you add/remove/rename policies) and `comment`.
     Use this when your intended order matches a clean `policyid` sequence
     (assign IDs in steps of 10: 10, 20, 30 … so you can insert later).
   - **`fortios_firewall_policy_move`** — moves one policy relative to another.
     Args: `policyid_src`, `policyid_dst`, `move` (`before` | `after`),
     optional `comment` and `vdomparam`. Use for surgical repositioning.

     > Provider caveat: `tofu destroy` on a `fortios_firewall_policy_move`
     > **does not restore the original sequence** — the move is one-way as far
     > as Terraform state is concerned.

3. **Read the official guides** (they are the authoritative source):
   - Policy move: <https://registry.terraform.io/providers/fortinetdev/fortios/latest/docs/guides/fgt_policymove>
   - Policy sort: <https://registry.terraform.io/providers/fortinetdev/fortios/latest/docs/guides/fgt_policysort>

> **Operational caveat for sort/move:** reordering rewrites the live policy
> table on a device whose config is already live (see §1). Schedule reorders in
> a change window. On busy units, a large re-sort can briefly disrupt sessions
> as policies are renumbered; where your process requires it, do bulk reorders
> during a maintenance window (and, for the most disruptive sorts, consider
> doing them while the unit is out of the active traffic path).

The FortiGate template ships a **commented** `fortios_firewall_policy_move`
example and documents the sort pattern in both `main.tf` comments and its
README.

### FMC — ordered items list

`fmc_access_rules` is a **single resource** that manages an **ordered**
`items = [ { ... }, { ... } ]` list under one
`access_control_policy_id = fmc_access_control_policy.<name>.id`. **The order of
the `items` list is the rule order** on the FTD (first-match). Optional
`category_name` / `section` group rules within the policy. Reorder by moving
objects within the `items` list, exactly like the PAN-OS rulebase.

---

## 3. Lockout safety

The classic enterprise-firewall accident: **a policy, interface, or NAT change
cuts off your own management access** — and now you cannot reach the device to
fix it. Because FortiGate changes are live instantly (§1) and PAN-OS/FMC
activation can also reach the management path, this risk is real on all three.

Rules of the road:

- **Keep an out-of-band (OOB) path you do not manage with Terraform.** A serial
  console, a dedicated OOB management port/network, or a separate jump host on a
  protected segment. If your only path to the firewall is the very thing you are
  about to change, you have no recovery path.
- **Never let your first apply touch the management interface** or the rule that
  permits your own admin source. Establish trust on a *non-management* rule
  first, confirm reachability, then iterate.
- **Test on non-management rules first.** Validate the workflow (plan → apply →
  activate → verify) on a low-stakes rule before touching anything that gates
  your own access.
- **Confirm your admin source is permitted before you apply.** If a template
  enforces default-deny or you tighten an admin-source CIDR, make sure the IP
  you are connecting from is still allowed *after* the change — and remember
  this includes the FortiGate REST-API **trusted-host** restriction (§4).
- **Interface and management-access resources are shipped COMMENTED OUT.** In
  all three templates, `panos_ethernet_interface` /
  `panos_ethernet_layer3_subinterface`, `fortios_system_interface`, and any
  management-access change are **disabled by default with a prominent lockout
  warning**. Editing an interface's IP/zone/allowaccess, or a NAT rule that
  rewrites the management path, is the fastest way to lock yourself out — these
  are opt-in, reviewed-by-hand changes, never the default.
- **Stage vs. live matters here too.** On PAN-OS the dangerous moment is the
  **commit**; on FMC it is the **deploy**; on FortiGate it is the **apply
  itself**. Have your recovery path ready *before* that moment, not after.
- **Have a rollback plan.** PAN-OS: don't commit, or revert the candidate /
  load a prior config. FMC: redeploy a prior version. FortiGate: restore from
  the config backup you took before applying.

---

## 4. Least-privilege API access

Use a **dedicated, scoped API identity per platform** — never your personal
super-admin, and never a shared break-glass account — so Terraform's blast
radius is bounded and its actions are auditable.

- **PAN-OS:** create a dedicated **admin** with a custom **admin role** limited
  to the objects/policies these templates manage, and generate an **API key for
  that admin** (the key inherits the admin's role). Pass it as `api_key`
  (preferred over `username`/`password`). The provider also supports an
  `auth_file`. Env-var fallbacks: `PANOS_HOSTNAME`, `PANOS_API_KEY`,
  `PANOS_USERNAME`, `PANOS_PASSWORD`, `PANOS_PORT`, `PANOS_PROTOCOL`,
  `PANOS_SKIP_VERIFY_CERTIFICATE`, `PANOS_TARGET`.
- **FortiGate/FortiOS:** create a **REST-API admin** with a scoped **admin
  profile** (accprofile) granting only firewall-policy/address/service write
  access, and generate that admin's **API token** (`token`). Crucially,
  FortiGate REST-API admins are tied to **trusted-host source IP(s)** — restrict
  the API admin to the CIDR your automation runs from. Scope by **VDOM**
  (`vdom`, default `root`). Env-var fallbacks: `FORTIOS_ACCESS_HOSTNAME`,
  `FORTIOS_ACCESS_TOKEN`, `FORTIOS_INSECURE`, `FORTIOS_CA_CABUNDLE`
  (a CA bundle file path; `FORTIOS_CA_CACERT` for a single CA cert).

  > The trusted-host restriction is also a lockout vector — if your runner's IP
  > is not in the API admin's trusted hosts, every apply fails with auth errors.
- **Cisco FMC:** create a **dedicated API user** with a least-privilege **user
  role** in FMC (or a scoped token for **cdFMC / Security Cloud Control**). The
  provider auto-detects auth: `username` + `password` for self-hosted FMC, or
  `token` for cdFMC/SCC. Env-var fallbacks: `FMC_URL`, `FMC_USERNAME`,
  `FMC_PASSWORD`, `FMC_TOKEN`, `FMC_INSECURE`, `FMC_REQTIMEOUT`, `FMC_RETRIES`.
  The FMC **REST API must be enabled** for any of this to work.

**Secrets handling (all platforms):** every credential/secret variable in these
templates is `sensitive = true` and **defaults to `null`**, so the provider's
environment-variable fallback works and nothing secret needs to live in a
committed file. **Never hardcode tokens, keys, or passwords.** Export them in
your shell or inject them from a secrets manager / CI secret store; keep them
out of `terraform.tfvars` (and out of git).

**Self-signed certificates / TLS verification — last resort.** Each provider can
skip TLS verification:

| Platform   | Variable / provider arg            | Env var                          |
| ---------- | ---------------------------------- | -------------------------------- |
| PAN-OS     | `skip_verify_certificate`          | `PANOS_SKIP_VERIFY_CERTIFICATE`  |
| FortiGate  | `insecure`                         | `FORTIOS_INSECURE`               |
| Cisco FMC  | `insecure` (**defaults to `true`**)| `FMC_INSECURE`                   |

Disabling TLS verification exposes the API session (and its admin token) to
man-in-the-middle interception. **Prefer importing the device's CA / proper
certificate** and leaving verification on. Note especially that the
`CiscoDevNet/fmc` provider's `insecure` **defaults to `true`** — for production,
**explicitly set `insecure = false`** and trust a real CA (the FortiGate
provider also supports `FORTIOS_CA_CABUNDLE` — or the
`cabundlefile = "/path/to/ca.pem"` provider argument — for exactly this;
use `FORTIOS_CA_CACERT` / `cacert` for a single CA certificate). Treat
`*_INSECURE` / `skip_verify_certificate = true` as a lab-only escape hatch.

---

## 5. Brownfield / importing existing config

Most enterprise firewalls already have a live config. **Do not point a template
at a populated device and apply blind** — Terraform will treat anything it
"owns" but doesn't see in state as something to create (risking **duplicates**)
or, for whole-list resources, as drift to reconcile (risking **deletions**).

- **Import before you manage.** For each object/rulebase you intend to manage,
  `tofu import` (or an `import {}` block) the existing resource into state
  first, then write matching HCL, then `tofu plan` until the plan is **empty
  (no changes)**. Only then are you safely managing it.
- **Read every `tofu plan` carefully on production devices.** Look specifically
  for unexpected **destroy** or **replace** actions and for whole-rulebase
  churn. A surprise replace on a security policy is an outage.
- **Use `-target` discipline and small applies.** On production, change one
  object or one rulebase at a time (`tofu apply -target=...`) so each change is
  small, reviewable, and quick to reason about — rather than one giant apply.
- **Beware whole-rulebase resources.** `panos_security_policy`,
  `panos_nat_policy`, and `fmc_access_rules` manage the **entire** ordered list.
  If your HCL omits a rule that exists on the device, Terraform will try to
  **remove** it to make the device match your list. When adopting an existing
  firewall, you must represent **every** rule you intend to keep, in order, or
  scope these resources to a rulebase/policy you fully own. The same caution
  applies to a sorted FortiGate policy table (§2).
- **Validate, don't activate, while adopting.** PAN-OS: import and `plan` to a
  clean candidate **without committing**. FMC: stage and `plan` **without
  deploying**. FortiGate has no staging buffer, so adopt with extra care —
  import, reach an empty plan, and only then make changes.

---

## 6. State sensitivity

Terraform/OpenTofu **state is sensitive data**, and for firewalls it is
*especially* sensitive:

- It can contain **API tokens, keys, and passwords** (anything the provider
  reads, and the values of `sensitive` variables) in **plaintext**.
- It contains your **entire security posture** — every zone, address, service,
  and the full ordered rulebase — a gift to an attacker who obtains it.

Therefore:

- **Use a remote, encrypted, access-controlled backend** for anything beyond a
  throwaway lab — e.g. S3 + KMS with state locking, Terraform/OpenTofu Cloud, or
  another backend that encrypts at rest and restricts read access. OpenTofu also
  supports **client-side state encryption**; enable it for an extra layer.
- **Never commit `terraform.tfstate` (or `*.tfstate.backup`) to git.** Ensure it
  is git-ignored.
- **Never commit a real `terraform.tfvars`.** Commit only
  `terraform.tfvars.example` with clearly-fake placeholders; keep real values in
  env vars or a secrets manager.
- **Restrict who can read state.** Read access to state is effectively admin
  access to the firewall. Scope backend permissions accordingly and audit them.

---

## 7. Version compatibility

Each provider supports a specific range of device OS / manager versions. Pin the
provider with `~>` (these templates already do) **and** confirm your device
firmware is in range before you start.

| Provider                 | Pinned in templates | Targets / supported versions                         | Compatibility reference |
| ------------------------ | ------------------- | ---------------------------------------------------- | ----------------------- |
| `PaloAltoNetworks/panos` | `~> 2.0` (v2.x)     | PAN-OS **10.1+** (provider **v2** required — v1.x is the legacy line) | <https://registry.terraform.io/providers/PaloAltoNetworks/panos/latest/docs> · <https://pan.dev/terraform/> |
| `fortinetdev/fortios`    | `~> 1.24`           | FortiOS **6.0 – 7.6**                                 | <https://registry.terraform.io/providers/fortinetdev/fortios/latest/docs> |
| `CiscoDevNet/fmc`        | `~> 2.4` (v2.x)     | Current **FMC / cdFMC / Security Cloud Control**      | <https://registry.terraform.io/providers/CiscoDevNet/fmc/latest/docs> |

> Mismatches surface as schema/API errors at `tofu plan`/`apply` (an attribute
> the provider expects may not exist on older firmware, or vice versa). When in
> doubt, check the provider's registry docs and its CHANGELOG for the firmware
> range of the exact version you pinned.

---

## 8. See also

Per-platform setup, variables, and the exact resources used live in each
template's README:

- Palo Alto PAN-OS / Panorama — [`../templates/paloalto-panos/README.md`](../templates/paloalto-panos/README.md)
- Fortinet FortiGate / FortiOS — [`../templates/fortinet-fortigate/README.md`](../templates/fortinet-fortigate/README.md)
- Cisco Firepower / FMC — [`../templates/cisco-firepower-fmc/README.md`](../templates/cisco-firepower-fmc/README.md)

For the homelab/SMB templates and repo-wide conventions, see the
[root README](../README.md).
