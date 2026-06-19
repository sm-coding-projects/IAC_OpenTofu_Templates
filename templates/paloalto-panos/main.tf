# ---------------------------------------------------------------------------
# main.tf
# ---------------------------------------------------------------------------
# Direct management of a STANDALONE PAN-OS NGFW. This template builds, in order:
#   1. Administrative tags (colored labels used to group/annotate rules).
#   2. Security zones: trust, untrust, dmz.
#   3. Address objects (internal subnet + admin host + DMZ web host) and a
#      static address group.
#   4. Service objects (one custom TCP, one custom UDP) and a service group.
#   5. The WHOLE security rulebase as a single, ORDERED panos_security_policy.
#   6. The WHOLE NAT rulebase as a single panos_nat_policy (outbound source NAT
#      + inbound destination NAT to a DMZ host).
#   7. (COMMENTED OUT) A layer-3 interface example — changing interfaces can
#      lock you out, so it is disabled by default.
#   8. (COMMENTED OUT) An OPTIONAL commit helper — see the COMMIT section.
#
# ===========================================================================
# !!! READ THIS FIRST — CANDIDATE CONFIG & COMMIT !!!
# ===========================================================================
# The panos v2 provider writes to the firewall's CANDIDATE configuration. Your
# changes are INERT until you COMMIT them on the firewall. `tofu apply` does NOT
# commit. There is NO commit resource and NO commit data source in v2.
# Recommended workflow: apply with OpenTofu, then COMMIT via the PAN-OS web UI
# (Commit -> Commit), the CLI (`commit`), or a reviewed pipeline step. An
# OPTIONAL, COMMENTED-OUT auto-commit helper is provided at the bottom of this
# file — auto-committing on every apply is risky on production. See the shared
# guide: ../../docs/enterprise-firewalls.md
#
# ===========================================================================
# !!! LOCKOUT WARNING — RULE ORDER MATTERS !!!
# ===========================================================================
# panos_security_policy manages the ENTIRE rulebase as one ordered list. Rules
# are evaluated TOP-DOWN, FIRST MATCH WINS. The final "deny-all" rule (#5 in the
# rules list) drops everything not explicitly allowed above it. If you reorder
# the list so deny-all is not last — or remove an allow rule your own access
# depends on — you can DROP management traffic and LOCK YOURSELF OUT. Always:
#   - keep out-of-band / console access available,
#   - `tofu plan` and READ it before applying,
#   - and remember nothing takes effect until you COMMIT (see above), so you can
#     revert the candidate config before committing if a plan looks wrong.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# LOCATION — STANDALONE vs PANORAMA.
# Nearly every panos v2 resource takes a `location = { ... }`. On a STANDALONE
# firewall we target a vsys, defined once here as a local so every resource
# stays consistent. CHANGE: var.vsys (default "vsys1").
#
# For PANORAMA you would instead use, e.g.:
#   location = { device_group = { name = "MyDG", rulebase = "pre-rulebase" } }
# for policies, and a template/template-stack location for zones/interfaces.
# Shared objects can use location = { shared = {} }. See the shared guide.
# ---------------------------------------------------------------------------
locals {
  vsys_location = {
    vsys = {
      name = var.vsys
    }
  }
}

# ---------------------------------------------------------------------------
# 1. Administrative tags.
#    Colored labels you can attach to objects and rules to group/annotate them
#    (e.g. show all "managed-by-tofu" rules in one color in the UI). `color`
#    accepts PAN-OS palette names color1..color42. CHANGE: names/colors freely.
# ---------------------------------------------------------------------------
resource "panos_administrative_tag" "managed" {
  location = local.vsys_location

  name     = "managed-by-tofu"
  color    = "color1" # red
  comments = "Objects and rules managed by OpenTofu."
}

resource "panos_administrative_tag" "egress" {
  location = local.vsys_location

  name     = "egress"
  color    = "color5" # blue
  comments = "Outbound / Internet-facing rules."
}

# ---------------------------------------------------------------------------
# 2. Security zones: trust, untrust, dmz.
#    Zones group interfaces by trust level and are referenced by name in
#    security/NAT rules. We create the zones only; interface-to-zone binding is
#    left to the (commented) interface example or your existing config, because
#    moving interfaces between zones can disrupt traffic. CHANGE: var.*_zone.
# ---------------------------------------------------------------------------
resource "panos_zone" "trust" {
  location = local.vsys_location

  name = var.trust_zone

  # Attach data interfaces here to bind them to this zone, e.g.:
  #   network = { layer3 = ["ethernet1/2"] }
  # Left empty so this template does not move your interfaces around.
}

resource "panos_zone" "untrust" {
  location = local.vsys_location

  name = var.untrust_zone
}

resource "panos_zone" "dmz" {
  location = local.vsys_location

  name = var.dmz_zone
}

# ---------------------------------------------------------------------------
# 3. Address objects + a static address group.
#    Address objects name a subnet/host so rules read clearly and update in one
#    place. `ip_netmask` accepts a host (/32) or a subnet. The address group
#    bundles members referenced by name. CHANGE: var.internal_subnet,
#    var.admin_host, var.dmz_web_host.
#    NOTE field naming (verified): panos_address uses `tags`; panos_address_group
#    uses `tag` (singular). Both are LISTS of tag names.
# ---------------------------------------------------------------------------
resource "panos_address" "internal_net" {
  location = local.vsys_location

  name        = "internal-net"
  description = "Internal/trusted subnet (managed by OpenTofu)."
  ip_netmask  = var.internal_subnet
  tags        = [panos_administrative_tag.managed.name]
}

resource "panos_address" "admin_host" {
  location = local.vsys_location

  name        = "admin-host"
  description = "Trusted admin workstation (managed by OpenTofu)."
  ip_netmask  = var.admin_host
  tags        = [panos_administrative_tag.managed.name]
}

resource "panos_address" "dmz_web_host" {
  location = local.vsys_location

  name        = "dmz-web-host"
  description = "DMZ web server, destination of inbound DNAT (managed by OpenTofu)."
  ip_netmask  = var.dmz_web_host
  tags        = [panos_administrative_tag.managed.name]
}

resource "panos_address_group" "internal_hosts" {
  location = local.vsys_location

  name        = "internal-hosts"
  description = "Static group of internal address objects (managed by OpenTofu)."

  # Static membership = explicit list of address-object names.
  static = [
    panos_address.internal_net.name,
    panos_address.admin_host.name,
  ]

  tag = [panos_administrative_tag.managed.name]
}

# ---------------------------------------------------------------------------
# 4. Service objects + a service group.
#    Service objects define protocol + destination port; rules reference them
#    by name instead of repeating port numbers. CHANGE: var.custom_tcp_port,
#    var.custom_udp_port. `destination_port` is a STRING in PAN-OS (it may be a
#    single port or a range like "8000-8100"), so we cast the numeric vars.
# ---------------------------------------------------------------------------
resource "panos_service" "custom_tcp" {
  location = local.vsys_location

  name        = "svc-custom-tcp"
  description = "Custom TCP service (managed by OpenTofu)."

  protocol = {
    tcp = {
      destination_port = tostring(var.custom_tcp_port)
    }
  }

  tags = [panos_administrative_tag.managed.name]
}

resource "panos_service" "custom_udp" {
  location = local.vsys_location

  name        = "svc-custom-udp"
  description = "Custom UDP service (managed by OpenTofu)."

  protocol = {
    udp = {
      destination_port = tostring(var.custom_udp_port)
    }
  }

  tags = [panos_administrative_tag.managed.name]
}

resource "panos_service_group" "custom_services" {
  location = local.vsys_location

  name = "svcgrp-custom"

  members = [
    panos_service.custom_tcp.name,
    panos_service.custom_udp.name,
  ]

  tags = [panos_administrative_tag.managed.name]
}

# ---------------------------------------------------------------------------
# 5. SECURITY POLICY — the entire ordered rulebase in ONE resource.
#    panos_security_policy owns the WHOLE security rulebase for this location,
#    given as an ORDERED `rules` list. This is the deterministic way to control
#    rule order (top-down, first match wins). The LAST rule is an explicit
#    deny-all with logging so unmatched traffic is dropped AND audited.
#
#    Field notes (verified against the v2 schema):
#      - source_zones / destination_zones / source_addresses /
#        destination_addresses / applications / services are SETS of strings.
#      - services: ["application-default"] uses each application's standard
#        ports; or ["any"] / a service-object name.
#      - action: allow | deny | drop | reset-client | reset-server | reset-both.
#      - log_end = true logs at session end (needed for most ACC/report tables).
#      - rule_type: universal (default) | intrazone | interzone.
#      - profile_setting.group attaches a Security Profile Group by name.
#
#    !!! ORDER / LOCKOUT: deny-all MUST stay last. Do not insert rules after it,
#    and make sure an allow rule covers the path you manage the firewall from.
# ---------------------------------------------------------------------------
resource "panos_security_policy" "rulebase" {
  location = local.vsys_location

  rules = [
    # --- Rule 1: trust -> untrust web browsing (App-ID + application-default).
    #     Allows internal users out to the Internet for web apps on their
    #     standard ports only. Attach a Security Profile Group via
    #     profile_setting.group if you have one (commented below).
    {
      name                  = "trust-to-untrust-web"
      description           = "Allow internal users outbound web (App-ID, default ports)."
      source_zones          = [panos_zone.trust.name]
      destination_zones     = [panos_zone.untrust.name]
      source_addresses      = [panos_address_group.internal_hosts.name]
      destination_addresses = ["any"]
      applications          = ["web-browsing", "ssl", "dns"]
      services              = ["application-default"]
      action                = "allow"
      log_end               = true
      rule_type             = "universal"
      tag                   = [panos_administrative_tag.egress.name]

      # profile_setting = {
      #   group = ["best-practice"] # name of a Security Profile Group on the FW
      # }
    },

    # --- Rule 2: trust -> dmz to the custom service ports on the web host.
    #     Internal users reach the DMZ app over the custom service group.
    {
      name                  = "trust-to-dmz-app"
      description           = "Allow internal users to the DMZ app on custom service ports."
      source_zones          = [panos_zone.trust.name]
      destination_zones     = [panos_zone.dmz.name]
      source_addresses      = [panos_address_group.internal_hosts.name]
      destination_addresses = [panos_address.dmz_web_host.name]
      applications          = ["any"]
      services              = [panos_service_group.custom_services.name]
      action                = "allow"
      log_end               = true
      rule_type             = "universal"
      tag                   = [panos_administrative_tag.managed.name]
    },

    # --- Rule 3: untrust -> dmz inbound HTTPS to the published web host.
    #     Pairs with the inbound destination-NAT rule in the NAT policy below.
    #     (Security policy matches the POST-NAT zone/address: dmz + dmz-web-host.)
    {
      name                  = "untrust-to-dmz-https"
      description           = "Allow Internet clients to the DMZ web server over HTTPS (post-NAT)."
      source_zones          = [panos_zone.untrust.name]
      destination_zones     = [panos_zone.dmz.name]
      source_addresses      = ["any"]
      destination_addresses = [panos_address.dmz_web_host.name]
      applications          = ["ssl", "web-browsing"]
      services              = ["application-default"]
      action                = "allow"
      log_end               = true
      rule_type             = "universal"
      tag                   = [panos_administrative_tag.managed.name]
    },

    # --- Rule 4: trust -> dmz admin management from the admin host only.
    #     Lets the trusted admin workstation reach DMZ hosts for management.
    {
      name                  = "admin-to-dmz-mgmt"
      description           = "Allow the admin host to manage DMZ hosts."
      source_zones          = [panos_zone.trust.name]
      destination_zones     = [panos_zone.dmz.name]
      source_addresses      = [panos_address.admin_host.name]
      destination_addresses = ["any"]
      applications          = ["ssh", "ping"]
      services              = ["application-default"]
      action                = "allow"
      log_end               = true
      rule_type             = "universal"
      tag                   = [panos_administrative_tag.managed.name]
    },

    # --- Rule 5: TERMINAL DENY-ALL (MUST STAY LAST).
    #     Drops and LOGS everything not explicitly allowed above. PAN-OS has
    #     implicit default rules, but an EXPLICIT logged deny gives you a clean
    #     audit trail and makes the default-deny intent obvious in the rulebase.
    #     action = "deny" applies the App-ID-recommended reset/drop per app.
    {
      name                  = "deny-all"
      description           = "Default-deny: drop and log all traffic not explicitly allowed (managed by OpenTofu)."
      source_zones          = ["any"]
      destination_zones     = ["any"]
      source_addresses      = ["any"]
      destination_addresses = ["any"]
      applications          = ["any"]
      services              = ["any"]
      action                = "deny"
      log_end               = true
      rule_type             = "universal"
      tag                   = [panos_administrative_tag.managed.name]
    },
  ]
}

# ---------------------------------------------------------------------------
# 6. NAT POLICY — the entire NAT rulebase in ONE resource.
#    panos_nat_policy owns the WHOLE NAT rulebase for this location as an
#    ordered `rules` list. We define:
#      - Outbound SOURCE NAT (trust -> untrust) using dynamic-ip-and-port,
#        hiding internal hosts behind the egress interface's address.
#      - Inbound DESTINATION NAT (untrust -> untrust) that forwards the public
#        service IP/HTTPS to the private DMZ web host.
#
#    Field notes (verified against the v2 schema):
#      - source_zones is a LIST; destination_zone is a LIST (singular name).
#      - `service` is a single STRING (e.g. "any" or a service-object name).
#      - source_translation.dynamic_ip_and_port.interface_address = {
#          interface = "...", ip = "..." (optional, if iface has multiple IPs) }.
#      - destination_translation = { translated_address = "...",
#          translated_port = <number> }. translated_address is a STRING IP,
#        so we strip the "/32" from the address variable with cidrhost(x, 0).
#
#    NAT vs SECURITY: NAT rules match on the PRE-NAT packet (original zones/
#    addresses), while the security policy matches the POST-NAT zone/address.
#    That is why the inbound DNAT here uses destination_zone = untrust, but the
#    matching security rule (#3 above) uses destination zone = dmz.
# ---------------------------------------------------------------------------
resource "panos_nat_policy" "rulebase" {
  location = local.vsys_location

  rules = [
    # --- Outbound source NAT: hide trust behind the egress interface IP. ---
    {
      name                  = "outbound-snat"
      description           = "Source NAT internal users to the Internet (dynamic-ip-and-port)."
      source_zones          = [panos_zone.trust.name]
      destination_zone      = [panos_zone.untrust.name]
      source_addresses      = [panos_address.internal_net.name]
      destination_addresses = ["any"]
      service               = "any"
      to_interface          = var.egress_interface

      source_translation = {
        dynamic_ip_and_port = {
          # Translate to whatever address the egress interface holds. Set `ip`
          # only if that interface has multiple addresses and you must pin one.
          interface_address = {
            interface = var.egress_interface
          }
        }
      }
    },

    # --- Inbound destination NAT: publish the DMZ web host to the Internet. ---
    {
      name                  = "inbound-dnat-web"
      description           = "Destination NAT public HTTPS to the DMZ web server."
      source_zones          = [panos_zone.untrust.name]
      destination_zone      = [panos_zone.untrust.name] # PRE-NAT dest zone = untrust
      source_addresses      = ["any"]
      destination_addresses = [panos_address.public_service_ip.name]
      service               = "service-https"

      destination_translation = {
        # translated_address is a plain IP string; strip the /32 from the var.
        translated_address = cidrhost(var.dmz_web_host, 0)
        translated_port    = 443
      }
    },
  ]
}

# ---------------------------------------------------------------------------
# Helper address object for the inbound DNAT public IP.
# (Defined here, next to the NAT rule that uses it, for readability.)
# ---------------------------------------------------------------------------
resource "panos_address" "public_service_ip" {
  location = local.vsys_location

  name        = "public-service-ip"
  description = "Public IP that inbound DNAT matches (managed by OpenTofu)."
  ip_netmask  = var.public_service_ip
  tags        = [panos_administrative_tag.managed.name]
}

# ===========================================================================
# 7. (OPTIONAL / ADVANCED) LAYER-3 INTERFACE EXAMPLE — COMMENTED OUT.
# ===========================================================================
# !!! LOCKOUT WARNING !!!
# Editing data interfaces — and ESPECIALLY anything touching management access —
# can DROP your connection to the firewall and LOCK YOU OUT. This is left
# COMMENTED OUT on purpose. Only enable it if you fully understand the impact,
# you have out-of-band/console access, and you have tested in a lab first.
#
# Notes:
#   - For a STANDALONE NGFW the interface location is `ngfw = {}` (NOT a vsys
#     location like the objects above). On Panorama use a template location.
#   - After creating the interface you would add it to a zone (see the `network`
#     block on panos_zone) and to a virtual router for it to carry traffic.
#
# resource "panos_ethernet_interface" "untrust_uplink" {
#   location = { ngfw = {} }
#
#   name    = var.egress_interface # e.g. "ethernet1/1"
#   comment = "Untrust uplink (managed by OpenTofu)."
#
#   layer3 = {
#     # Static IP on the interface. Use a list of { name = "<ip/mask>" }.
#     ips = [
#       { name = "203.0.113.2/24" },
#     ]
#     # Attach an interface management profile to allow/deny mgmt services on
#     # this interface. DO NOT enable HTTPS/SSH on an untrust interface without
#     # a strict source policy, or you risk exposing management to the Internet.
#     # interface_management_profile = "mgmt-restricted"
#   }
# }

# ===========================================================================
# 8. (OPTIONAL / ADVANCED) AUTO-COMMIT HELPER — COMMENTED OUT.
# ===========================================================================
# panos v2 has NO commit resource/data source. The block below shows how you
# COULD trigger a PAN-OS commit from `tofu apply` via the XML API, using a
# terraform_data resource with a local-exec provisioner.
#
# !!! WARNING — auto-committing on every apply is RISKY on production. A bad
# plan becomes live the instant it commits, with no human review gate. The
# RECOMMENDED default is to commit manually (UI: Commit -> Commit; CLI: commit)
# or from a reviewed pipeline AFTER inspecting the candidate config. See
# ../../docs/enterprise-firewalls.md for the staging -> activation pattern.
#
# To use it: uncomment, ensure curl is available on the machine running tofu,
# and export PANOS_HOSTNAME + PANOS_API_KEY (the same key the provider uses).
# `triggers_replace` re-runs the commit whenever the rulebase changes.
#
# resource "terraform_data" "commit" {
#   # Re-commit whenever the security or NAT policy changes.
#   triggers_replace = [
#     jsonencode(panos_security_policy.rulebase.rules),
#     jsonencode(panos_nat_policy.rulebase.rules),
#   ]
#
#   # Reads PANOS_HOSTNAME / PANOS_API_KEY from the environment so no secret is
#   # written into state or config. --fail makes a non-2xx HTTP status error out.
#   provisioner "local-exec" {
#     command = <<-EOT
#       curl --fail --silent --show-error -G "https://$PANOS_HOSTNAME/api/" \
#         --data-urlencode "type=commit" \
#         --data-urlencode "cmd=<commit></commit>" \
#         --data-urlencode "key=$PANOS_API_KEY"
#     EOT
#   }
#
#   depends_on = [
#     panos_security_policy.rulebase,
#     panos_nat_policy.rulebase,
#   ]
# }
