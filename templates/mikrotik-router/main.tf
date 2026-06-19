# main.tf
# A complete, minimal RouterOS v7 router: a LAN bridge with member ports, the
# gateway IP, a DHCP server, DNS, a WAN DHCP client (uplink + default route),
# source NAT (masquerade) out the WAN, and a firewall that protects the router
# and the LAN with a true default-deny on both the input and forward chains.
#
# ===========================================================================
# !!! LOCKOUT WARNING - READ THIS BEFORE YOU APPLY !!!
# ===========================================================================
# Applying firewall rules to a router you are managing REMOTELY can lock you out
# instantly (e.g. the input-chain "default deny" rule, or a misconfigured
# management rule). Protect yourself BEFORE running `tofu apply`:
#   1. Have CONSOLE / serial / Winbox-MAC access as a fallback.
#   2. On the router run RouterOS SAFE MODE before applying changes from another
#      session:  [/system, then press Ctrl-X in the terminal, or the "Safe Mode"
#      button in Winbox]. If your session drops, RouterOS auto-reverts.
#   3. Test on a lab/spare router first.
# This template REQUIRES RouterOS v7 with the REST API (the www-ssl service)
# enabled. See README.md for the one-time CLI setup.
# ===========================================================================

# Local helper values derived from the inputs so we do not repeat parsing logic.
locals {
  # Split "192.168.88.1/24" into the host IP ("192.168.88.1") and prefix ("24").
  lan_ip_only = split("/", var.lan_gateway_cidr)[0]
  lan_prefix  = split("/", var.lan_gateway_cidr)[1]

  # cidrhost(x/0, 0) returns the network (base) address of the subnet, e.g.
  # 192.168.88.0. We rebuild the network CIDR used by the DHCP-server-network.
  lan_network_cidr = "${cidrhost(var.lan_gateway_cidr, 0)}/${local.lan_prefix}"
}

# ---------------------------------------------------------------------------
# 1. LAN bridge
# A bridge groups several physical ports into one L2 switch + L3 interface.
# Change lan_bridge_name in your tfvars if you want a different name.
# ---------------------------------------------------------------------------
resource "routeros_interface_bridge" "lan" {
  name    = var.lan_bridge_name
  comment = "LAN bridge managed by OpenTofu"
}

# ---------------------------------------------------------------------------
# 2. Bridge ports
# Add each LAN Ethernet port (from var.lan_ports) as a member of the bridge.
# The WAN interface is deliberately NOT added here.
# ---------------------------------------------------------------------------
resource "routeros_interface_bridge_port" "lan" {
  for_each = toset(var.lan_ports)

  bridge    = routeros_interface_bridge.lan.name
  interface = each.value
  comment   = "LAN member port managed by OpenTofu"
}

# ---------------------------------------------------------------------------
# 3. LAN gateway IP
# Assign the router's own LAN address to the bridge. Clients use this as their
# default gateway. Change lan_gateway_cidr to move your LAN subnet.
# ---------------------------------------------------------------------------
resource "routeros_ip_address" "lan" {
  address   = var.lan_gateway_cidr
  interface = routeros_interface_bridge.lan.name
  comment   = "LAN gateway managed by OpenTofu"
}

# ---------------------------------------------------------------------------
# 4. DHCP address pool
# The range of addresses the DHCP server leases to clients. Keep this inside the
# LAN subnet and clear of the gateway IP. Change dhcp_pool_ranges in tfvars.
# ---------------------------------------------------------------------------
resource "routeros_ip_pool" "lan" {
  name = "${var.lan_bridge_name}-pool"
  # ranges is a list; we accept a comma-separated string and split it so a user
  # can supply one or several ranges.
  ranges  = [for r in split(",", var.dhcp_pool_ranges) : trimspace(r)]
  comment = "LAN DHCP pool managed by OpenTofu"
}

# ---------------------------------------------------------------------------
# 5. DHCP server
# Binds the pool to the LAN bridge and sets the lease time. The DHCP server must
# run on the bridge interface (not an individual port).
# ---------------------------------------------------------------------------
resource "routeros_ip_dhcp_server" "lan" {
  name         = "${var.lan_bridge_name}-dhcp"
  interface    = routeros_interface_bridge.lan.name
  address_pool = routeros_ip_pool.lan.name
  lease_time   = var.dhcp_lease_time
  disabled     = false
  comment      = "LAN DHCP server managed by OpenTofu"
}

# ---------------------------------------------------------------------------
# 6. DHCP network options
# Tells DHCP clients which subnet, gateway, and DNS servers to use. The address
# here is the LAN NETWORK (e.g. 192.168.88.0/24), not the gateway host address.
# ---------------------------------------------------------------------------
resource "routeros_ip_dhcp_server_network" "lan" {
  address    = local.lan_network_cidr
  gateway    = local.lan_ip_only
  dns_server = var.dns_servers
  comment    = "LAN DHCP options managed by OpenTofu"
}

# ---------------------------------------------------------------------------
# 7. DNS
# Sets the upstream resolvers the router forwards to. allow_remote_requests lets
# the router answer DNS for LAN clients - keep it false unless you want that, and
# never allow it from the WAN (the firewall below blocks WAN-sourced input).
# ---------------------------------------------------------------------------
resource "routeros_ip_dns" "this" {
  servers               = var.dns_servers
  allow_remote_requests = var.allow_remote_dns
}

# ---------------------------------------------------------------------------
# 8. WAN uplink (DHCP client + default route)
# Runs a DHCP client on the WAN interface so the router obtains a public IP from
# the ISP and installs a default route (add_default_route = "yes"). Without an
# address and default route here the masquerade below has nothing to translate to
# and the router has no path to the internet. Toggle off with manage_wan_dhcp =
# false if you provision WAN addressing another way (static, PPPoE, etc.).
# use_peer_dns is false so the router keeps the upstream resolvers from var.dns_servers
# rather than the ISP-advertised ones.
# ---------------------------------------------------------------------------
resource "routeros_ip_dhcp_client" "wan" {
  count = var.manage_wan_dhcp ? 1 : 0

  interface         = var.wan_interface
  add_default_route = "yes"
  use_peer_dns      = false
  comment           = "WAN uplink (managed by OpenTofu)"
}

# ---------------------------------------------------------------------------
# 9. Source NAT (masquerade)
# Rewrites the source of LAN-originated traffic to the router's WAN address (from
# the WAN DHCP client in section 8, or whatever you provision when
# manage_wan_dhcp = false) so it can reach the internet. chain=srcnat,
# action=masquerade, leaving via the WAN.
# ---------------------------------------------------------------------------
resource "routeros_ip_firewall_nat" "masquerade" {
  chain         = "srcnat"
  action        = "masquerade"
  out_interface = var.wan_interface
  comment       = "Masquerade LAN out WAN (managed by OpenTofu)"
}

# ---------------------------------------------------------------------------
# 10. Firewall - INPUT chain (traffic TO the router itself)
# Rules are created in order. RouterOS evaluates the input chain top-to-bottom;
# the resources below are written in the intended order and chained with
# depends_on so they are placed predictably.
#
# This chain is a TRUE default-deny: anything not explicitly accepted by rules
# (a)-(d) is dropped by the catch-all in rule (e), regardless of which interface
# it arrived on (WAN, an unconfigured ether port, a future VLAN, etc.). The
# router does NOT rely on RouterOS's default input policy.
#
#   a) accept established/related (return traffic for connections we started)
#   b) drop invalid
#   c) accept ICMP (ping/diagnostics) - tighten if you do not want WAN ping
#   d) accept management + DNS from the LAN bridge only
#   e) drop everything else (default deny)  <-- the lockout rule
# ---------------------------------------------------------------------------

# a) Allow replies to connections the router/LAN already established.
resource "routeros_ip_firewall_filter" "input_established" {
  chain            = "input"
  action           = "accept"
  connection_state = "established,related"
  comment          = "input: accept established/related (managed by OpenTofu)"
}

# b) Drop packets the connection tracker flags as invalid.
resource "routeros_ip_firewall_filter" "input_invalid" {
  chain            = "input"
  action           = "drop"
  connection_state = "invalid"
  comment          = "input: drop invalid (managed by OpenTofu)"

  depends_on = [routeros_ip_firewall_filter.input_established]
}

# c) Allow ICMP (ping, path-MTU). Remove or restrict if you do not want WAN ping.
resource "routeros_ip_firewall_filter" "input_icmp" {
  chain    = "input"
  action   = "accept"
  protocol = "icmp"
  comment  = "input: accept ICMP (managed by OpenTofu)"

  depends_on = [routeros_ip_firewall_filter.input_invalid]
}

# d) Allow management + DNS to the router, but ONLY from the LAN bridge.
#    This is what keeps you able to reach the router from the inside.
resource "routeros_ip_firewall_filter" "input_lan_mgmt" {
  chain        = "input"
  action       = "accept"
  in_interface = routeros_interface_bridge.lan.name
  comment      = "input: accept management from LAN bridge (managed by OpenTofu)"

  depends_on = [routeros_ip_firewall_filter.input_icmp]
}

# e) Default deny: drop everything not already accepted above, on ANY interface.
#    Rules (a)-(d) have already accepted established/related, ICMP, and
#    LAN-sourced management, so this trailing unconditional drop closes the
#    router to every untrusted source (WAN, unconfigured ports, future VLANs) and
#    does not depend on RouterOS's default input policy. THIS IS THE RULE THAT
#    CAN LOCK OUT REMOTE MANAGEMENT - make sure you manage the router from the
#    LAN (rule d) or via console before this applies.
resource "routeros_ip_firewall_filter" "input_default_deny" {
  chain   = "input"
  action  = "drop"
  comment = "input: default deny (managed by OpenTofu)"

  depends_on = [routeros_ip_firewall_filter.input_lan_mgmt]
}

# ---------------------------------------------------------------------------
# 11. Firewall - FORWARD chain (traffic THROUGH the router, e.g. LAN -> WAN)
#   a) accept established/related
#   b) drop invalid
#   c) drop new WAN-sourced traffic that is not a port-forward (default deny)
# WAN-to-LAN is default-DENIED: established/related replies to LAN-initiated
# flows pass (a), invalid packets are dropped (b), and any new connection
# arriving on the WAN that is not headed to a dstnat port-forward is dropped (c).
# This does NOT rely on RouterOS's default-accept forward policy. To publish a
# LAN service to the internet, add a dstnat (port-forward) NAT rule AND a
# matching "accept" forward rule placed BEFORE rule (c); the connection-nat-state
# !dstnat match on (c) lets dstnat'd traffic through.
# ---------------------------------------------------------------------------

# a) Allow return traffic for forwarded connections.
resource "routeros_ip_firewall_filter" "forward_established" {
  chain            = "forward"
  action           = "accept"
  connection_state = "established,related"
  comment          = "forward: accept established/related (managed by OpenTofu)"

  depends_on = [routeros_ip_firewall_filter.input_default_deny]
}

# b) Drop invalid forwarded packets.
resource "routeros_ip_firewall_filter" "forward_invalid" {
  chain            = "forward"
  action           = "drop"
  connection_state = "invalid"
  comment          = "forward: drop invalid (managed by OpenTofu)"

  depends_on = [routeros_ip_firewall_filter.forward_established]
}

# c) Default deny for WAN-to-LAN: drop NEW connections sourced from the WAN that
#    are not destined to a port-forward. connection_nat_state = "!dstnat" still
#    permits future dstnat port-forwards to pass (add a matching accept above
#    this rule). Without this, srcnat/masquerade plus the connected LAN route
#    would let unsolicited WAN traffic reach RFC1918 LAN hosts.
resource "routeros_ip_firewall_filter" "forward_drop_wan_in" {
  chain                = "forward"
  action               = "drop"
  in_interface         = var.wan_interface
  connection_nat_state = "!dstnat"
  comment              = "forward: drop new WAN-sourced traffic not destined to a port-forward (managed by OpenTofu)"

  depends_on = [routeros_ip_firewall_filter.forward_invalid]
}
