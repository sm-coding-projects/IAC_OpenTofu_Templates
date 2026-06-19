# ---------------------------------------------------------------------------
# main.tf
# ---------------------------------------------------------------------------
# Builds a small, realistic FortiGate (NGFW) policy as code over the REST API:
#   1. Address objects: the LAN subnet, and the DMZ host (single IP).
#   2. An address group bundling the above (referenced by policies).
#   3. A custom TCP service for a published application port.
#   4. A VIP (Virtual IP) that does destination NAT / port forwarding so an
#      external IP:port maps to the internal DMZ server IP:port.
#   5. Firewall policies, each with an EXPLICIT policyid:
#        - 1: LAN -> WAN outbound allow, with source NAT and full logging.
#        - 2: WAN -> DMZ inbound allow to the published VIP/service.
#   6. A static route to a downstream network.
#   7. (COMMENTED OUT) A system interface example with a LOCKOUT warning.
#   8. (COMMENTED OUT) A fortios_firewall_policy_move example showing how to
#      pin runtime ordering of two policies.
#
# ===========================================================================
# !!! RULE ORDERING — READ THIS !!!
# ===========================================================================
# FortiGate evaluates firewall policies TOP-DOWN and stops at the FIRST match.
# OpenTofu/Terraform does NOT guarantee the runtime ORDER in which these
# policies land on the device — the order they are created in does not reliably
# equal the sequence FortiGate matches them in. To make ordering deterministic:
#
#   1. Set an EXPLICIT, intentional `policyid` on EVERY policy (done below).
#      Lower-numbered, more-specific allows should precede broad allows, and a
#      deny (if you add one) should sit where you intend it to.
#   2. If exact device ordering matters, use the provider's move/sort tooling
#      to assert it in state. See the COMMENTED `fortios_firewall_policy_move`
#      example near the bottom of this file, the provider guide:
#        registry.terraform.io/providers/fortinetdev/fortios/latest/docs/guides/fgt_policymove
#      and the related `fortios_firewall_security_policysort` resource.
#
# Putting a more-permissive policy ahead of a more-specific one can silently
# shadow the specific rule. Plan the policyid numbering deliberately.
# ===========================================================================
#
# !!! LOCKOUT WARNING !!!
# This template does NOT change interface IPs or management access by default
# (the fortios_system_interface block is commented out). Editing an interface,
# its `ip`, or its `allowaccess` (ping/https/ssh/...) over the REST API can cut
# off your own management path and LOCK YOU OUT. Keep console/out-of-band access
# available and test from a second path before changing anything network-facing.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Locals: convert CIDR inputs to the "IP NETMASK" format FortiGate expects.
# FortiOS address `subnet` and router `dst` are space-separated "addr mask"
# strings (e.g. "192.0.2.0 255.255.255.0"), NOT CIDR. We derive them here so
# the variables can stay in friendly CIDR notation.
# ---------------------------------------------------------------------------
locals {
  lan_subnet_fos       = "${cidrhost(var.lan_subnet, 0)} ${cidrnetmask(var.lan_subnet)}"
  static_route_dst_fos = "${cidrhost(var.static_route_dst, 0)} ${cidrnetmask(var.static_route_dst)}"
}

# ---------------------------------------------------------------------------
# 1a. Address object: the internal LAN subnet.
#     type "ipmask" + `subnet` "addr netmask" describes a network.
#     CHANGE: set var.lan_subnet to your real internal subnet (CIDR).
# ---------------------------------------------------------------------------
resource "fortios_firewall_address" "lan_subnet" {
  name    = "LAN_SUBNET"
  type    = "ipmask"
  subnet  = local.lan_subnet_fos
  comment = "Internal LAN subnet (managed by OpenTofu)."
}

# ---------------------------------------------------------------------------
# 1b. Address object: a single DMZ host.
#     A /32 host is just type "ipmask" with a 255.255.255.255 netmask.
#     CHANGE: set var.dmz_host_ip to your real DMZ server IP.
# ---------------------------------------------------------------------------
resource "fortios_firewall_address" "dmz_host" {
  name    = "DMZ_HOST"
  type    = "ipmask"
  subnet  = "${var.dmz_host_ip} 255.255.255.255"
  comment = "Published DMZ server host (managed by OpenTofu)."
}

# ---------------------------------------------------------------------------
# 2. Address group: bundle the LAN subnet + DMZ host so a policy can reference
#    one name. Each `member` block names an existing address object.
#    CHANGE: add/remove member blocks to match the objects you want grouped.
# ---------------------------------------------------------------------------
resource "fortios_firewall_addrgrp" "internal_group" {
  name    = "INTERNAL_GRP"
  comment = "Group of internal address objects (managed by OpenTofu)."

  member {
    name = fortios_firewall_address.lan_subnet.name
  }

  member {
    name = fortios_firewall_address.dmz_host.name
  }
}

# ---------------------------------------------------------------------------
# 3. Custom service: a single TCP application port.
#    `protocol = "TCP/UDP/SCTP"` is the FortiGate family for port-based
#    services; the actual port goes in `tcp_portrange` as "lo-hi" (here a
#    single port expressed as "N-N").
#    This service is matched by the inbound WAN->DMZ policy. On FortiOS the
#    policy `service` is compared against the ORIGINAL (pre-DNAT) destination
#    port — i.e. the VIP's EXTERNAL port — NOT the mapped/internal port. So the
#    service MUST be driven from var.vip_external_port (the published port), or
#    the policy will never match the published traffic. CHANGE: var.vip_external_port.
# ---------------------------------------------------------------------------
resource "fortios_firewallservice_custom" "app_service" {
  name          = "APP_TCP_${var.vip_external_port}"
  protocol      = "TCP/UDP/SCTP"
  tcp_portrange = "${var.vip_external_port}-${var.vip_external_port}"
  category      = "General"
  comment       = "Custom application TCP service (managed by OpenTofu)."
}

# ---------------------------------------------------------------------------
# 4. VIP — destination NAT / port forward.
#    External clients hitting var.vip_external_ip : var.vip_external_port are
#    forwarded to the internal server var.vip_mapped_ip : var.vip_mapped_port.
#      - type "static-nat" + portforward "enable" = single-port forward.
#      - extintf is the WAN interface receiving the traffic.
#      - mappedip is a NESTED block whose `range` is the internal target IP.
#    CHANGE: the four vip_* variables to match your published service.
# ---------------------------------------------------------------------------
resource "fortios_firewall_vip" "app_dnat" {
  name        = "APP_VIP"
  type        = "static-nat"
  extintf     = var.wan_interface
  extip       = var.vip_external_ip
  extport     = tostring(var.vip_external_port)
  mappedport  = tostring(var.vip_mapped_port)
  protocol    = "tcp"
  portforward = "enable"
  comment     = "Destination NAT for the published app (managed by OpenTofu)."

  # The internal IP(s) the VIP forwards to. A single host = one range entry.
  mappedip {
    range = var.vip_mapped_ip
  }
}

# ---------------------------------------------------------------------------
# 5a. Policy 1 — LAN -> WAN outbound ALLOW.
#     Source-NATs internal clients out the WAN, logs all traffic.
#       - policyid 1: EXPLICIT id (see RULE ORDERING note at top of file).
#       - srcintf/dstintf/srcaddr/dstaddr/service are name-referenced blocks.
#       - nat "enable" applies source NAT (egress masquerade).
#       - logtraffic "all" logs allowed + denied; schedule "always".
#     CHANGE: tighten srcaddr/dstaddr/service from "all" for least privilege.
# ---------------------------------------------------------------------------
resource "fortios_firewall_policy" "lan_to_wan" {
  policyid   = 1
  name       = "LAN-to-WAN-outbound"
  action     = "accept"
  schedule   = "always"
  status     = "enable"
  logtraffic = "all"
  nat        = "enable"

  srcintf {
    name = var.lan_interface
  }

  dstintf {
    name = var.wan_interface
  }

  # Source = the internal LAN subnet object (not "all") so this is scoped.
  srcaddr {
    name = fortios_firewall_address.lan_subnet.name
  }

  # Destination "all" = any external host. Tighten for least privilege.
  dstaddr {
    name = "all"
  }

  # "ALL" is the built-in any-service object. Replace with specific services
  # (e.g. the custom app service, or HTTP/HTTPS) for least privilege.
  service {
    name = "ALL"
  }
}

# ---------------------------------------------------------------------------
# 5b. Policy 2 — WAN -> DMZ inbound ALLOW to the published VIP.
#     The dstaddr is the VIP object, so traffic to the external IP:port is
#     accepted and destination-NATed to the internal server by the VIP (#4).
#       - policyid 2: EXPLICIT id (after policy 1; see RULE ORDERING note).
#       - dstintf is the DMZ interface (where the real server lives).
#       - service is the custom app service, which MUST match the VIP's
#         EXTERNAL (pre-NAT) port. FortiOS matches the policy service against
#         the ORIGINAL destination port before the VIP's destination NAT, so
#         the service is built from var.vip_external_port (NOT the mapped port).
#       - nat "disable": the VIP already performs the destination NAT; we do
#         NOT also source-NAT inbound here.
#     LOCKOUT/EXPOSURE: this opens an inbound path from the WAN. Keep srcaddr
#     tight ("all" here for the example) and the service narrow in production.
# ---------------------------------------------------------------------------
resource "fortios_firewall_policy" "wan_to_dmz" {
  policyid   = 2
  name       = "WAN-to-DMZ-app"
  action     = "accept"
  schedule   = "always"
  status     = "enable"
  logtraffic = "all"
  nat        = "disable"

  srcintf {
    name = var.wan_interface
  }

  dstintf {
    name = var.dmz_interface
  }

  # Source "all" = any Internet client. Restrict to known networks in prod.
  srcaddr {
    name = "all"
  }

  # Destination is the VIP object — this is how inbound DNAT policies are
  # written on FortiGate (reference the VIP, not the raw internal IP).
  dstaddr {
    name = fortios_firewall_vip.app_dnat.name
  }

  # Only the published application port is allowed inbound.
  service {
    name = fortios_firewallservice_custom.app_service.name
  }
}

# ---------------------------------------------------------------------------
# 6. Static route to a downstream network via a next-hop gateway.
#    `dst` is "addr netmask" (derived from CIDR), `gateway` is the next hop,
#    `device` is the egress interface. `seq_num` is the route's identifier.
#    CHANGE: var.static_route_dst / var.static_route_gateway, and the device.
# ---------------------------------------------------------------------------
resource "fortios_router_static" "downstream" {
  seq_num = 1
  dst     = local.static_route_dst_fos
  gateway = var.static_route_gateway
  device  = var.lan_interface
  status  = "enable"
  comment = "Static route to a downstream network (managed by OpenTofu)."
}

# ===========================================================================
# 7. (COMMENTED OUT) System interface example — !!! LOCKOUT WARNING !!!
# ===========================================================================
# Changing an interface's `ip` or `allowaccess` over the REST API can sever
# your own management connection and LOCK YOU OUT of the FortiGate. This block
# is intentionally COMMENTED OUT. Only enable it if:
#   - the change does NOT touch the interface you manage the device through, AND
#   - you have working console / out-of-band access as a fallback, AND
#   - you have tested the change from a second path.
#
# `ip` uses the "addr netmask" format. `allowaccess` is a space-separated list
# of management services (e.g. "ping https ssh"). `mode` is static/dhcp/pppoe.
#
# resource "fortios_system_interface" "example" {
#   name        = var.dmz_interface
#   vdom        = var.fortios_vdom
#   mode        = "static"
#   ip          = "198.51.100.1 255.255.255.0"
#   allowaccess = "ping"          # do NOT add https/ssh unless you mean to
#   description = "DMZ interface (managed by OpenTofu) — EDIT WITH CARE"
#   status      = "up"
# }

# ===========================================================================
# 8. (COMMENTED OUT) Enforce runtime policy ORDER with fortios_firewall_policy_move.
# ===========================================================================
# Terraform does not guarantee on-device policy order (see the RULE ORDERING
# note at the top). If you need policy 2 to sit AFTER policy 1 on the device in
# a deterministic way, assert it with a move resource. Schema (verified):
#   - policyid_src : the policy being moved
#   - policyid_dst : the policy it is positioned relative to
#   - move         : "before" or "after"
# Reference: registry.terraform.io/providers/fortinetdev/fortios/latest/docs/guides/fgt_policymove
#
# resource "fortios_firewall_policy_move" "dmz_after_lan" {
#   policyid_src = fortios_firewall_policy.wan_to_dmz.policyid  # move policy 2
#   policyid_dst = fortios_firewall_policy.lan_to_wan.policyid  # relative to policy 1
#   move         = "after"
#
#   # Ensure both policies exist before attempting to reorder them.
#   depends_on = [
#     fortios_firewall_policy.lan_to_wan,
#     fortios_firewall_policy.wan_to_dmz,
#   ]
# }
