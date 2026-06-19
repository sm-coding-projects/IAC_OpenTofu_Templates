# MikroTik RouterOS v7 Router (OpenTofu template)

A reusable [OpenTofu](https://opentofu.org/) template that turns a fresh MikroTik
router into a working internet gateway using the
[`terraform-routeros/routeros`](https://registry.terraform.io/providers/terraform-routeros/routeros/latest)
provider. It builds:

- a **LAN bridge** (`bridge-lan`) with your chosen Ethernet ports,
- the **LAN gateway IP** on the bridge,
- a **DHCP server** (pool + per-subnet gateway/DNS options),
- **DNS** forwarding to upstream resolvers,
- a **WAN uplink** via a DHCP client on the WAN interface (obtains a public IP and
  installs the default route; toggle with `manage_wan_dhcp`),
- **source NAT** (masquerade) out the WAN, and
- a **firewall** that protects the router (input chain) and the LAN (forward
  chain), with a **true default-deny** on both: anything not explicitly accepted
  is dropped, and WAN-to-LAN traffic is denied unless it matches a port-forward.

This template targets **homelab and small-business** operators who are new to
OpenTofu. Copy it, fill in values, and deploy.

---

## ⚠️ Read this first - you can lock yourself out

Applying firewall rules to a router you manage **remotely** can cut your own
connection instantly. The `input: default deny` rule and the LAN-only management
rule are exactly the kind of change that does this.

Before you run `tofu apply`:

1. **Have a fallback**: console/serial cable, or Winbox via MAC address.
2. **Use RouterOS Safe Mode** when applying from another machine. In a RouterOS
   terminal press **Ctrl-X** (or click **Safe Mode** in Winbox) before the
   change; if your session drops, RouterOS automatically reverts the changes.
3. **Test on a spare/lab router** first if you can.

You have been warned. The same warning is repeated at the top of `main.tf`.

---

## Prerequisites

- **RouterOS v7** (this template uses the v7 REST API).
- **OpenTofu >= 1.9.0** installed (`tofu version`).
- The router's **REST API over HTTPS (`www-ssl` service) enabled** and reachable
  from the machine running OpenTofu.

### One-time RouterOS setup: enable the REST API (www-ssl)

The REST API the provider uses runs on the `www-ssl` service, which needs a TLS
certificate. Run this once on the router (terminal / Winbox CLI). The example
generates a self-signed certificate; for production use your own CA-signed cert.

```routeros
# 1) Create and sign a self-signed certificate
/certificate
add name=local-https common-name=router.example.com key-size=2048 days-valid=3650
sign local-https

# 2) Bind that certificate to the www-ssl service and enable it
/ip/service
set www-ssl certificate=local-https disabled=no

# (optional but recommended) disable the plaintext API/www if you do not need them
# set www disabled=yes
```

After this, the router answers at `https://<router-ip>`. Because the certificate
is self-signed, set `ros_insecure = true` (or `ROS_INSECURE=true`), or supply a
CA certificate via `ros_ca_certificate` - see the self-signed gotcha below.

---

## Secrets via environment variables (recommended)

Never commit credentials. Leave the auth variables unset and export the `ROS_*`
environment variables; the provider reads them automatically when the matching
variable is `null`:

| Variable             | Environment variable  | Notes                                  |
| -------------------- | --------------------- | -------------------------------------- |
| `ros_hosturl`        | `ROS_HOSTURL`         | `https://<router-ip>` (www-ssl URL)    |
| `ros_username`       | `ROS_USERNAME`        | defaults to `admin`                    |
| `ros_password`       | `ROS_PASSWORD`        | **sensitive** - always use the env var |
| `ros_insecure`       | `ROS_INSECURE`        | `true` for self-signed certs           |
| `ros_ca_certificate` | `ROS_CA_CERTIFICATE`  | optional PEM CA cert                    |

```bash
export ROS_HOSTURL="https://192.0.2.1"
export ROS_USERNAME="admin"
export ROS_PASSWORD="your-real-password"
export ROS_INSECURE="true"   # if the router uses the default self-signed cert
```

---

## Variables

| Variable             | Type           | Default                          | Description                                                                 |
| -------------------- | -------------- | -------------------------------- | --------------------------------------------------------------------------- |
| `ros_hosturl`        | `string`       | `null`                           | Router REST URL, e.g. `https://192.0.2.1`. Must be `https://`. Env: `ROS_HOSTURL`. |
| `ros_username`       | `string`       | `"admin"`                        | API username. Env: `ROS_USERNAME`.                                          |
| `ros_password`       | `string` (sensitive) | `null`                     | API password. Prefer `ROS_PASSWORD`.                                        |
| `ros_insecure`       | `bool`         | `false`                          | Skip TLS verification (needed for self-signed). Env: `ROS_INSECURE`.        |
| `ros_ca_certificate` | `string`       | `null`                           | Optional PEM CA cert path/content. Env: `ROS_CA_CERTIFICATE`.               |
| `wan_interface`      | `string`       | `"ether1"`                       | Internet-facing uplink interface.                                           |
| `manage_wan_dhcp`    | `bool`         | `true`                           | Run a DHCP client on the WAN to get a public IP + default route. Set `false` if WAN addressing is provisioned elsewhere (static/PPPoE/factory client). |
| `lan_ports`          | `list(string)` | `["ether2","ether3","ether4"]`   | Ports bridged together as the LAN (must not include the WAN).               |
| `lan_bridge_name`    | `string`       | `"bridge-lan"`                   | Name of the LAN bridge.                                                     |
| `lan_gateway_cidr`   | `string`       | `"192.168.88.1/24"`              | Router's LAN IP + prefix; gateway for clients. Validated as IPv4 CIDR.      |
| `dhcp_pool_ranges`   | `string`       | `"192.168.88.10-192.168.88.254"` | DHCP lease range(s); comma-separate multiple. Stay inside the LAN subnet.   |
| `dhcp_lease_time`    | `string`       | `"1h"`                           | Lease duration (`30m`, `1h`, `3d`, ...).                                    |
| `dns_servers`        | `list(string)` | `["1.1.1.1","9.9.9.9"]`          | Upstream resolvers for the router and DHCP clients.                         |
| `allow_remote_dns`   | `bool`         | `false`                          | Let the router answer DNS for the LAN. Never expose on WAN.                 |

Every variable has a `validation` block guarding common foot-guns (bad CIDRs,
empty interface names, WAN-in-LAN, malformed durations, etc.).

---

## How to deploy

```bash
# 1) Copy this template somewhere and enter it
cp -r templates/mikrotik-router my-router && cd my-router

# 2) Provide your values
cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars        # set interfaces, subnet, DHCP, DNS

# 3) Provide secrets via the environment (see table above)
export ROS_HOSTURL="https://<router-ip>"
export ROS_USERNAME="admin"
export ROS_PASSWORD="your-real-password"
export ROS_INSECURE="true"      # if self-signed cert

# 4) Initialize, review, and apply
tofu init
tofu plan
tofu apply                      # consider RouterOS Safe Mode first!
```

To tear the configuration back out:

```bash
tofu destroy
```

---

## Gotchas

### Self-signed TLS certificate
A fresh RouterOS box presents a **self-signed** certificate on `www-ssl`. With
`ros_insecure = false` (the default), OpenTofu will refuse to connect with a
certificate-verification error. Fix it one of two ways:

- Quick (homelab): set `ros_insecure = true` (or `ROS_INSECURE=true`).
- Proper: install a CA-signed cert on the router, or export the router's CA and
  point `ros_ca_certificate` (or `ROS_CA_CERTIFICATE`) at the PEM file, leaving
  `ros_insecure = false`.

### Lockout
See the warning at the top. The firewall input chain is a **true default-deny**:
it accepts established/related, ICMP, and management traffic **only from the LAN
bridge**, then **drops everything else on every interface** (the `input: default
deny` rule). It does not rely on RouterOS's default input policy, so an
unconfigured port, a port not yet in the bridge, or a future VLAN is dropped too,
not just the named WAN port. If you manage the router over the WAN, you will lose
access. Manage from the LAN, or add your own narrowly scoped management rule
**before** the default-deny rule (use the provider's `place_before`) before
applying. Use Safe Mode.

### WAN-to-LAN is default-denied (port-forwards)
The forward chain is also default-deny for inbound traffic: it accepts
established/related, drops invalid, and then **drops new connections arriving on
the WAN** unless they are headed to a port-forward (the
`forward: drop new WAN-sourced traffic...` rule matches
`connection-nat-state=!dstnat`). Masquerade plus the connected LAN route would
otherwise let unsolicited WAN packets reach RFC1918 LAN hosts; this closes that
gap. To publish a LAN service to the internet you must add **both**:

1. a **dstnat** (port-forward) NAT rule (`chain=dstnat`, `action=dst-nat`,
   `in-interface = wan_interface`, the external port, and `to-addresses` /
   `to-ports` of the LAN host), and
2. a matching **forward `accept`** rule placed **before** the
   `forward_drop_wan_in` rule (use `place_before`). The `!dstnat` match on the
   drop rule lets the dstnat'd traffic through once an accept exists.

### WAN uplink / internet access
By default (`manage_wan_dhcp = true`) the template runs a DHCP client on the WAN
interface that obtains a public IP from the ISP and installs the default route,
so masquerade has an address to translate to and the LAN reaches the internet. If
your ISP does not use DHCP (static address, PPPoE, etc.) set
`manage_wan_dhcp = false`; the template then does **not** manage WAN addressing
or the default route, and you must provision them yourself for internet access to
work.

### Rule ordering
RouterOS evaluates firewall rules **in order**. This template creates the rules
in the intended sequence and uses `depends_on` so they are added in that order.
If you insert more rules later, mind their position - a `drop` placed above an
`accept` will shadow it. The provider also exposes `place_before` for precise
placement when you need it.

### DHCP range must match the subnet
`dhcp_pool_ranges` must fall inside the subnet defined by `lan_gateway_cidr` and
must not include the gateway address. Mismatches lead to clients that cannot get
or use a lease.

---

## Files

| File                       | Purpose                                                       |
| -------------------------- | ------------------------------------------------------------- |
| `providers.tf`             | OpenTofu + provider version pins and the provider connection. |
| `variables.tf`             | All inputs, with descriptions, defaults, and validation.      |
| `main.tf`                  | Bridge, ports, IP, DHCP, DNS, NAT, and firewall resources.    |
| `outputs.tf`               | IDs and addresses produced by the apply.                      |
| `terraform.tfvars.example` | Copy to `terraform.tfvars` and edit (fake placeholders only). |
| `README.md`                | This document.                                                |
