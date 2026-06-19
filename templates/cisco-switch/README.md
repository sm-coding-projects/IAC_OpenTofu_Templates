# Cisco IOS-XE Switch: VLANs + Access/Trunk Interfaces (RESTCONF)

An enterprise-oriented OpenTofu template that configures a Cisco switch running
**IOS-XE** via the [CiscoDevNet/iosxe](https://registry.terraform.io/providers/CiscoDevNet/iosxe/latest)
provider over **RESTCONF**. It creates two VLANs (a data VLAN and a
voice/guest VLAN), configures one **access** port, and configures one **trunk**
port.

This is the enterprise alternative to the MikroTik / OPNsense homelab switch
templates in this repo.

---

## What this template creates

| Resource                       | Purpose                                                |
| ------------------------------ | ------------------------------------------------------ |
| `iosxe_vlan.data`              | Data VLAN (default ID 10, name `DATA`)                 |
| `iosxe_vlan.voice`             | Voice/Guest VLAN (default ID 20, name `VOICE`)         |
| `iosxe_interface_switchport.access` | An access port (single untagged VLAN), default Gi1/0/1 |
| `iosxe_interface_switchport.trunk`  | A trunk port (tagged VLANs), default Gi1/0/24          |

> **Layer-2 config lives on a dedicated resource.** In this provider, switchport
> settings (access/trunk mode, access VLAN, allowed VLANs) are **not** arguments
> on `iosxe_interface_ethernet`. They live on the separate
> `iosxe_interface_switchport` resource, which is what this template uses.

---

## Prerequisites

1. **OpenTofu >= 1.9.0** installed (`tofu version`).
2. A Cisco switch running **IOS-XE** that supports RESTCONF (most Catalyst 9000,
   ISR 1000/4000, and Catalyst 3850/9300 series on recent IOS-XE).
3. **RESTCONF enabled** on the switch with HTTPS and a privilege-15 local user.

### Enable RESTCONF on the switch

Connect to the switch console/SSH and run (in `configure terminal`):

```
! Create a local privilege-15 user the provider will log in as
username admin privilege 15 secret <your-strong-password>

! Use local AAA so the local user above is honoured
aaa new-model
aaa authentication login default local
aaa authorization exec default local

! Enable the HTTPS server (RESTCONF rides on it) and disable plain HTTP
ip http secure-server
no ip http server

! Turn on RESTCONF
restconf
end
write memory
```

Verify it is up:

```
show platform software yang-management process
! and confirm the HTTPS listener
show ip http server status
```

You should now be able to reach `https://<switch-ip>/restconf/` and authenticate
with the local user.

---

## Variables

| Variable              | Type   | Default                  | Description                                                                 |
| --------------------- | ------ | ------------------------ | --------------------------------------------------------------------------- |
| `iosxe_url`           | string | `null`                   | RESTCONF base URL, e.g. `https://switch.example.com`. Falls back to `IOSXE_URL`. |
| `iosxe_username`      | string | `null`                   | Privilege-15 local user. Falls back to `IOSXE_USERNAME`.                     |
| `iosxe_password`      | string | `null` (sensitive)       | User password. **Set via `IOSXE_PASSWORD`**. Falls back to `IOSXE_PASSWORD`. |
| `iosxe_insecure`      | bool   | `null`                   | Skip TLS verification (set `true` for the switch's self-signed cert). Falls back to `IOSXE_INSECURE`. |
| `interface_type`      | string | `"GigabitEthernet"`      | Interface family for the access/trunk ports.                                 |
| `data_vlan_id`        | number | `10`                     | Data VLAN ID (1-4094).                                                       |
| `data_vlan_name`      | string | `"DATA"`                 | Data VLAN name (1-32 chars, no spaces).                                      |
| `voice_vlan_id`       | number | `20`                     | Voice/Guest VLAN ID (1-4094).                                               |
| `voice_vlan_name`     | string | `"VOICE"`                | Voice/Guest VLAN name (1-32 chars, no spaces).                               |
| `access_interface`    | string | `"GigabitEthernet1/0/1"` | Full name of the access port.                                                |
| `access_vlan`         | number | `10`                     | VLAN assigned to the access port (1-4094).                                  |
| `trunk_interface`     | string | `"GigabitEthernet1/0/24"`| Full name of the trunk port.                                                |
| `trunk_allowed_vlans` | string | `"10,20"`                | Comma-separated VLAN list allowed on the trunk.                             |

> **Interface names vary by platform.** A 24-port Catalyst stack member uses
> names like `GigabitEthernet1/0/1`; an ISR might use `GigabitEthernet0/0/0`;
> faster ports use families such as `TenGigabitEthernet` or `HundredGigE`. Set
> `interface_type` to the family and give the full port name in
> `access_interface` / `trunk_interface` — the template strips the family prefix
> to produce the bare port id (e.g. `1/0/1`) the provider expects. Run
> `show interfaces status` on the switch to see the exact names.

---

## Secrets via environment variables

Never commit credentials. Any auth argument left `null` (or omitted from
`terraform.tfvars`) is read from the matching environment variable:

| Variable         | Environment variable |
| ---------------- | -------------------- |
| `iosxe_url`      | `IOSXE_URL`          |
| `iosxe_username` | `IOSXE_USERNAME`     |
| `iosxe_password` | `IOSXE_PASSWORD`     |
| `iosxe_insecure` | `IOSXE_INSECURE`     |

```bash
export IOSXE_URL='https://192.0.2.10'
export IOSXE_USERNAME='admin'
export IOSXE_PASSWORD='your-strong-password'
export IOSXE_INSECURE='true'   # only while using the self-signed cert
```

---

## Usage

```bash
# 1. Copy the example vars and edit them
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars

# 2. Export your password (and any other secrets) as env vars
export IOSXE_PASSWORD='your-strong-password'

# 3. Initialise, review, and apply
tofu init
tofu plan
tofu apply

# 4. When you want to remove what this template created
tofu destroy
```

---

## Outputs

| Output                  | Description                                  |
| ----------------------- | -------------------------------------------- |
| `data_vlan_id`          | ID of the created data VLAN.                 |
| `data_vlan_name`        | Name of the created data VLAN.               |
| `voice_vlan_id`         | ID of the created voice/guest VLAN.          |
| `voice_vlan_name`       | Name of the created voice/guest VLAN.        |
| `access_interface_name` | Full name of the configured access interface.|
| `access_interface_vlan` | VLAN assigned to the access interface.        |
| `trunk_interface_name`  | Full name of the configured trunk interface. |
| `trunk_allowed_vlans`   | VLAN IDs permitted on the trunk.             |

---

## Notes & gotchas

- **`url` vs `host`:** Upstream the provider has begun deprecating the `url`
  argument in favour of `host` (with a separate `protocol`). In the pinned
  `~> 0.18.0` series `url` is still accepted and selects RESTCONF; this template
  uses `url` plus an explicit `protocol = "restconf"`. If you upgrade the
  provider and see a deprecation warning, switch `url` to `host` in
  `providers.tf` and `variables.tf`.
- **`protocol` default is NETCONF.** The provider defaults to NETCONF; this
  template explicitly sets `protocol = "restconf"` so the HTTPS RESTCONF
  endpoint is used.
- **`access_vlan` / `trunk_allowed_vlans` are strings** in this provider, not
  numbers. The template converts `access_vlan` with `tostring()` for you.
- **VLAN must exist before the port references it.** The switchport resources
  `depends_on` both VLANs so ordering is correct on the first apply.
- This template intentionally configures Layer-2 switching only. It does not
  create SVIs (`interface Vlan10`) or IP addressing.
