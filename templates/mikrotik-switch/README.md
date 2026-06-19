# MikroTik Switch — Bridge VLAN Filtering (RouterOS)

Configure a MikroTik switch/router running **RouterOS v7** as a proper 802.1Q
VLAN switch using OpenTofu and the
[`terraform-routeros/routeros`](https://registry.terraform.io/providers/terraform-routeros/routeros/latest)
provider.

This template builds a textbook **bridge VLAN filtering** setup:

- one **bridge** with `vlan_filtering` controlled by a variable,
- **access ports** (untagged, each pinned to a single VLAN via its PVID),
- **trunk/uplink ports** (tagged, carrying every VLAN),
- a **per-VLAN membership table** (who is tagged vs untagged in each VLAN),
- a tagged **management VLAN interface** on the bridge so you can still reach
  the switch after filtering is enabled.

It demonstrates three VLANs out of the box: a management VLAN, a data VLAN, and
a voice/guest VLAN.

---

## ⚠️ LOCKOUT WARNING — read before you apply

Enabling `vlan_filtering` changes how **every** frame on the bridge is treated,
all at once. If the VLAN you currently use to manage the switch is not set up
correctly, **you will lose access the instant filtering turns on** and may need
console/serial or a physical reset to recover.

To stay safe, filtering must be effectively the **last** thing you enable:

1. **First apply with `enable_vlan_filtering = false`.** This creates the
   bridge, ports, VLAN table, and management VLAN interface **without enforcing
   them**.
2. **Verify your management path:**
   - the **bridge itself is a tagged member** of `management_vlan_id` (this
     template does that automatically), and
   - the port you actually reach the switch through is correct — an **access**
     port whose PVID is the management VLAN, or a **trunk** that tags the
     management VLAN to your router/PC.
3. **Then set `enable_vlan_filtering = true` and apply again.**

> Tip: keep a serial/console cable handy the first time you flip filtering on.

---

## Prerequisites

- A MikroTik device running **RouterOS v7** (the REST API used by this provider
  is v7-only).
- The **REST API enabled** and reachable over HTTPS:
  - RouterOS exposes REST via the `www-ssl` service. Make sure it is enabled and
    you can reach `https://<switch-ip>/rest`.
  - The default certificate is self-signed, so you will typically set
    `ros_insecure = true` (or `export ROS_INSECURE=true`).
- A user account with permission to manage interfaces/bridge.
- [OpenTofu](https://opentofu.org/) **>= 1.9.0** installed (`tofu version`).

---

## Secrets & environment variables

Never commit real credentials. Auth variables default to `null`; when null, the
provider reads these environment variables instead:

| Variable        | Env var        | Purpose                                   |
| --------------- | -------------- | ----------------------------------------- |
| `ros_hosturl`   | `ROS_HOSTURL`  | REST API base URL, e.g. `https://192.0.2.1` |
| `ros_username`  | `ROS_USERNAME` | Login username                            |
| `ros_password`  | `ROS_PASSWORD` | Login password (sensitive)                |
| `ros_insecure`  | `ROS_INSECURE` | `true` to skip TLS verification           |

```sh
export ROS_HOSTURL="https://192.0.2.1"
export ROS_USERNAME="admin"
export ROS_PASSWORD="your-password"
export ROS_INSECURE="true"   # only for the default self-signed cert
```

---

## Variables

| Name                     | Type          | Default                                      | Description                                                                 |
| ------------------------ | ------------- | -------------------------------------------- | --------------------------------------------------------------------------- |
| `ros_hosturl`            | `string`      | `null`                                       | REST API URL; falls back to `$ROS_HOSTURL`.                                  |
| `ros_username`           | `string`      | `null`                                       | Username; falls back to `$ROS_USERNAME`.                                     |
| `ros_password`           | `string`      | `null` (sensitive)                           | Password; falls back to `$ROS_PASSWORD`.                                     |
| `ros_insecure`           | `bool`        | `null`                                       | Skip TLS verify; falls back to `$ROS_INSECURE`.                             |
| `bridge_name`            | `string`      | `"bridge1"`                                  | Name of the bridge that owns all switched ports/VLANs.                       |
| `enable_vlan_filtering`  | `bool`        | `false`                                      | Globally enable 802.1Q VLAN filtering (see lockout warning). Flip to `true` only after verifying the management path. |
| `management_vlan_id`     | `number`      | `1`                                          | VLAN used to reach the switch CPU; bridge is tagged here. Range 1–4094.      |
| `data_vlan_id`           | `number`      | `10`                                         | Primary data VLAN for client ports. Range 1–4094.                           |
| `voice_or_guest_vlan_id` | `number`      | `20`                                         | Second VLAN for voice/guest devices. Range 1–4094.                          |
| `access_ports`           | `map(number)` | `{ether2=10, ether3=10, ether4=20}`          | Interface => untagged access VLAN id (becomes that port's PVID).             |
| `trunk_ports`            | `list(string)`| `["ether1"]`                                 | Interfaces carrying all VLANs tagged (uplinks). Don't also list as access.   |

> **Don't list the same interface in both `access_ports` and `trunk_ports`.**
> A port is either an untagged access port or a tagged trunk.

---

## What pvid / tagged / untagged mean

- **Untagged (access) port** — carries exactly one VLAN with no 802.1Q tag.
  The **PVID** (Port VLAN ID) is stamped onto frames that arrive untagged, and
  frames for that VLAN leave the port untagged. Plug an ordinary PC/printer here.
- **Tagged (trunk) port** — carries many VLANs, each frame keeps its 802.1Q
  tag so the device on the other end knows the VLAN. Use for uplinks to a
  router or another switch.
- **The bridge** is an internal port (the switch CPU). To manage the switch
  over a VLAN, the bridge must be a **tagged member** of that VLAN — this
  template adds the bridge to `management_vlan_id` automatically.

---

## Usage

```sh
# 1. Copy and edit the example variables.
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars  (and/or export the ROS_* env vars)

# 2. Initialise the provider.
tofu init

# 3. Review what will change.
tofu plan

# --- Recommended safe rollout for VLAN filtering ---
# First apply with enable_vlan_filtering = false in terraform.tfvars:
tofu apply

# Verify your management path still works (bridge tagged in mgmt VLAN, your
# port in the right VLAN), THEN set enable_vlan_filtering = true and:
tofu apply
```

To tear everything down:

```sh
tofu destroy
```

---

## Outputs

| Output                     | Description                                                       |
| -------------------------- | ----------------------------------------------------------------- |
| `bridge_name`              | Name of the managed bridge.                                       |
| `vlan_filtering_enabled`   | Whether VLAN filtering is currently enforced.                     |
| `configured_vlan_ids`      | All VLAN ids configured on the bridge.                            |
| `access_port_vlan_map`     | Interface => untagged (PVID) VLAN id.                             |
| `trunk_ports`              | Interfaces configured as tagged trunks.                          |
| `vlan_tagged_members`      | Per-VLAN tagged member ports (incl. the bridge on the mgmt VLAN). |
| `vlan_untagged_members`    | Per-VLAN untagged (access) member ports.                          |
| `management_vlan_interface`| Name of the tagged management VLAN interface on the bridge.       |

---

## Notes & next steps

- This template does **not** assign an IP address to the management VLAN
  interface. To give the switch a static mgmt IP, add a `routeros_ip_address`
  resource pointing at `routeros_interface_vlan.management.name`, or run a DHCP
  client on it.
- VLAN ids must be 1–4094. Every id used in `access_ports` should match one of
  the three VLAN id variables so the membership table includes it.
