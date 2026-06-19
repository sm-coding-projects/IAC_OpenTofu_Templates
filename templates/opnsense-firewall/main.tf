# ---------------------------------------------------------------------------
# main.tf
# ---------------------------------------------------------------------------
# Builds a small, default-deny OPNsense firewall policy on the LAN interface:
#   1. An alias for the trusted admin host/network.
#   2. An alias for the admin management ports (so one TCP rule covers all).
#   3. A pass rule letting the admin source reach the firewall's management
#      ports (SSH / HTTPS web UI) on the LAN interface.
#   4. A pass rule letting LAN clients reach the web (HTTP/HTTPS) out the WAN.
#   5. A terminal BLOCK rule on the LAN interface that drops everything the
#      pass rules above did not explicitly allow — this is what makes the
#      policy genuinely default-deny instead of relying on OPNsense's built-in
#      "Default allow LAN to any" rule.
#   6. (Optional) A local DNS host override served by Unbound.
#
# DEFAULT-DENY ON LAN: OPNsense already blocks unsolicited WAN inbound traffic
# implicitly, but the LAN interface ships with a built-in "Default allow LAN to
# any" rule, so without an explicit terminal block the LAN side stays fully
# permissive. The block rule (#5 below) runs AFTER the pass rules (higher
# `sequence`) and uses `quick`, so allowed admin/web traffic passes while
# everything else on LAN is denied. NOTE: the built-in "Default allow LAN to
# any" rule is NOT removed by this template; because our block rule is `quick`
# and evaluates before the automatic/built-in rules, it still produces a
# default-deny result. If you want to be certain, disable the built-in rule
# under Firewall -> Rules -> LAN after applying.
#
# All pass rules are STATEFUL (stateful_firewall.type = "keep"), so reply
# traffic for an allowed connection is automatically permitted — you do NOT need
# a separate "established/related" rule the way you would on a stateless device.
#
# !!! LOCKOUT WARNING !!!
# These rules ADD to your existing ruleset; they do not replace OPNsense's
# built-in anti-lockout rule. This template now installs an explicit terminal
# BLOCK rule on the LAN interface (see #5), so admin access depends on the
# admin pass rule (#3, lower `sequence`) matching FIRST. Before you `tofu
# apply`, make sure the host you are managing OPNsense from is included in
# `admin_source`. If you later TIGHTEN admin_source (or disable the anti-lockout
# rule in the GUI) and your own IP is not covered, the terminal block rule can
# LOCK YOU OUT of the web UI and SSH. Always keep console/physical access
# available, and test from a second path first.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# 1. Alias: trusted admin source.
#    A "host" alias holds one or more hosts/CIDRs you can reference by name
#    (TrustedAdmins) in firewall rules instead of typing the address inline.
#    CHANGE: set var.admin_source to your real admin host/subnet.
# ---------------------------------------------------------------------------
resource "opnsense_firewall_alias" "admin_source" {
  name        = "TrustedAdmins"
  type        = "host"
  content     = [var.admin_source]
  enabled     = true
  stats       = true
  description = "Hosts/networks permitted to manage this firewall (managed by OpenTofu)."
}

# ---------------------------------------------------------------------------
# 2. Alias: admin management ports.
#    A "port" alias bundles all management ports (e.g. 22 and 443) so a single
#    rule can match them. CHANGE: set var.admin_ports if you use other ports.
# ---------------------------------------------------------------------------
resource "opnsense_firewall_alias" "admin_ports" {
  name        = "AdminPorts"
  type        = "port"
  content     = var.admin_ports
  enabled     = true
  description = "Management ports (SSH / HTTPS web UI) reachable by TrustedAdmins (managed by OpenTofu)."
}

# ---------------------------------------------------------------------------
#    Alias: outbound web ports (HTTP 80 + HTTPS 443).
#    Defined explicitly (rather than relying on a built-in service name) so the
#    template is self-contained and predictable across OPNsense versions.
# ---------------------------------------------------------------------------
resource "opnsense_firewall_alias" "web_ports" {
  name        = "WebPorts"
  type        = "port"
  content     = ["80", "443"]
  enabled     = true
  description = "Outbound web ports (HTTP/HTTPS) for LAN clients (managed by OpenTofu)."
}

# ---------------------------------------------------------------------------
# 3. Pass rule: admin management access TO the firewall on the LAN interface.
#    Source = TrustedAdmins alias, destination port = AdminPorts alias.
#    `quick = true` makes this rule take effect immediately on a match.
#    Aliases are referenced in rules by NAME (prefixed with a leading bare
#    name); OPNsense resolves the alias to its contents at apply time.
#    CHANGE: var.lan_interface must be the interface admins connect through.
# ---------------------------------------------------------------------------
resource "opnsense_firewall_filter" "admin_to_firewall" {
  enabled     = true
  sequence    = 10
  description = "Allow TrustedAdmins to reach firewall management ports on LAN (OpenTofu)."

  # Which interface this rule lives on. Use the internal name (e.g. "lan").
  interface = {
    interface = [var.lan_interface]
  }

  filter = {
    action    = "pass"
    direction = "in"
    protocol  = "TCP"
    quick     = true
    log       = true

    # Only the trusted admin alias may use this rule.
    source = {
      net = opnsense_firewall_alias.admin_source.name
    }

    # Destination "(self)" is expressed as "any" host here, restricted to the
    # management ports alias. Tighten `net` to your firewall's LAN IP if you
    # want to allow management ONLY to the firewall and not to LAN clients.
    destination = {
      net  = "any"
      port = opnsense_firewall_alias.admin_ports.name
    }
  }

  # Stateful: reply packets for an allowed session are auto-permitted.
  stateful_firewall = {
    type = "keep"
  }
}

# ---------------------------------------------------------------------------
# 4. Pass rule: LAN clients -> WAN web traffic (HTTP 80 + HTTPS 443).
#    Because the rule is stateful ("keep"), the return/established traffic for
#    these connections is allowed automatically — no extra inbound rule needed.
#    CHANGE: var.lan_interface / var.wan_interface for your setup.
# ---------------------------------------------------------------------------
resource "opnsense_firewall_filter" "lan_web_out" {
  enabled     = true
  sequence    = 20
  description = "Allow LAN clients to reach the web (HTTP/HTTPS) and track state (OpenTofu)."

  # Rule is evaluated on the LAN interface where the client traffic arrives.
  interface = {
    interface = [var.lan_interface]
  }

  filter = {
    action    = "pass"
    direction = "in"
    protocol  = "TCP"
    quick     = true

    # Any host on the LAN side.
    source = {
      net = "any"
    }

    # To any web server, on the WebPorts alias (80 + 443).
    destination = {
      net  = "any"
      port = opnsense_firewall_alias.web_ports.name
    }
  }

  stateful_firewall = {
    type = "keep"
  }
}

# ---------------------------------------------------------------------------
# 5. Terminal default-deny: BLOCK everything else inbound on the LAN interface.
#    This is what turns the policy into a genuine default-deny instead of
#    leaning on OPNsense's built-in "Default allow LAN to any" rule. It uses a
#    high `sequence` (9999) so it is evaluated AFTER the admin (#3, seq 10) and
#    web (#4, seq 20) pass rules, and `quick = true` so a match terminates
#    evaluation immediately and drops the packet. `protocol = "any"` so it
#    catches every protocol the pass rules did not explicitly allow.
#
#    LOCKOUT: because this denies anything the pass rules above did not match,
#    keep `admin_source` correct (see the lockout warning at the top of this
#    file) and keep console/physical access available.
# ---------------------------------------------------------------------------
resource "opnsense_firewall_filter" "lan_default_deny" {
  enabled     = true
  sequence    = 9999
  description = "Default-deny: block all other inbound LAN traffic not explicitly allowed (OpenTofu)."

  interface = {
    interface = [var.lan_interface]
  }

  filter = {
    action    = "block"
    direction = "in"
    protocol  = "any"
    quick     = true
    log       = true

    # Match any source/destination — this is the catch-all terminal rule.
    source = {
      net = "any"
    }
    destination = {
      net = "any"
    }
  }
}

# ---------------------------------------------------------------------------
# 6. (Optional) Local DNS host override served by Unbound.
#    Resolves firewall.example.com to the firewall's LAN IP for clients using
#    OPNsense as their resolver. This is illustrative — edit hostname/domain/
#    server, or delete this resource if you do not run Unbound DNS here.
# ---------------------------------------------------------------------------
resource "opnsense_unbound_host_override" "firewall_record" {
  enabled     = true
  type        = "A"
  hostname    = "firewall"
  domain      = "example.com"
  server      = "192.0.2.1"
  description = "Local DNS A record for the firewall (managed by OpenTofu)."
}
