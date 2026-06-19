# ===========================================================================
# main.tf  --  Cisco Firepower (FTD) managed via FMC / cdFMC / SCC
# ===========================================================================
#
#  !!!!!!!!!!!!!!!!!  DEPLOY + LOCKOUT WARNING -- READ THIS  !!!!!!!!!!!!!!!!!
#
#  Two-stage model: STAGING vs ACTIVATION.
#    * `tofu apply` only STAGES objects/policy/rules on the FMC. Nothing
#      reaches the FTD data plane yet -- the changes are INERT.
#    * The FTD only enforces them after a DEPLOY (fmc_device_deploy below,
#      gated by var.enable_deploy). A deploy BRIEFLY affects the data plane
#      (Snort restart / policy push) and can drop in-flight sessions.
#
#  RULE ORDERING (first-match wins):
#    * fmc_access_rules manages ONE ordered `items = [...]` list. The ORDER of
#      the list IS the rule order in the policy. A BROAD allow/block placed
#      ABOVE a narrower rule will shadow it. Put specific rules first.
#    * Anything not matched by a rule hits the policy DEFAULT ACTION
#      (var.default_action, default BLOCK = deny-by-default).
#
#  LOCKOUT:
#    * This template does NOT manage management-plane access (HTTPS/SSH to the
#      FMC or to the FTD management interface) -- those live outside the data
#      plane access policy. But a careless access policy + deploy can still cut
#      off services you rely on. Before you deploy:
#        1. Confirm the access control policy is ASSIGNED to the device in FMC
#           (Policies > Access Control > assign the policy to var.device_name).
#           A deploy only pushes a policy that is assigned to the device.
#        2. Review `tofu plan` AND the FMC deployment preview.
#        3. Keep out-of-band access to the FTD (console / management IP) in
#           case a push goes wrong.
#    * Interface / management-access changes are intentionally OUT OF SCOPE and
#      NOT created here (see the commented note in section 8).
#
#  !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
# ===========================================================================


# ---------------------------------------------------------------------------
# 1. Resolve the managed FTD device (no hardcoded UUIDs)
# ---------------------------------------------------------------------------
# The device must already be ONBOARDED to FMC. We look it up by name so we can
# reference data.fmc_device.this.id wherever a device UUID is required.
#
# CHANGE: var.device_name (the device's name in FMC).
# ---------------------------------------------------------------------------
data "fmc_device" "this" {
  name = var.device_name
}


# ---------------------------------------------------------------------------
# 2. Resolve security zones by name (no hardcoded UUIDs)
# ---------------------------------------------------------------------------
# Zones already exist in FMC (created when you configured the FTD's interfaces).
# We resolve them by name so access rules can reference their ids.
#
# CHANGE: var.inside_zone_name / var.outside_zone_name / var.dmz_zone_name.
# ---------------------------------------------------------------------------
data "fmc_security_zone" "inside" {
  name = var.inside_zone_name
}

data "fmc_security_zone" "outside" {
  name = var.outside_zone_name
}

data "fmc_security_zone" "dmz" {
  name = var.dmz_zone_name
}


# ---------------------------------------------------------------------------
# 3. Network & host objects
# ---------------------------------------------------------------------------
# Reusable address objects referenced by the rules below. Creating them here
# (instead of using literals everywhere) keeps rules readable and lets you
# reuse them across policies.
#
# CHANGE: the CIDRs/IP via var.inside_subnet_cidr, var.dmz_subnet_cidr,
# var.dmz_server_ip.
# ---------------------------------------------------------------------------

# Inside / trusted subnet (type "Network" when referenced in rules).
resource "fmc_network" "inside" {
  name        = "net-inside"
  prefix      = var.inside_subnet_cidr
  description = "Inside/trusted subnet (managed by OpenTofu)"
}

# DMZ subnet.
resource "fmc_network" "dmz" {
  name        = "net-dmz"
  prefix      = var.dmz_subnet_cidr
  description = "DMZ subnet (managed by OpenTofu)"
}

# A single DMZ server host object (type "Host" when referenced in rules).
resource "fmc_host" "dmz_server" {
  name        = "host-dmz-app"
  ip          = var.dmz_server_ip
  description = "DMZ application server (managed by OpenTofu)"
}


# ---------------------------------------------------------------------------
# 4. Network group (bundles objects so rules can reference one name)
# ---------------------------------------------------------------------------
# Members reference objects we created above by their .id (and name). Add more
# entries or `literals = [{ value = "..." }]` for ad-hoc CIDRs.
#
# CHANGE: add/remove members as your internal address space grows.
# ---------------------------------------------------------------------------
resource "fmc_network_group" "internal" {
  name        = "grp-internal"
  description = "Internal address space: inside + dmz (managed by OpenTofu)"

  objects = [
    {
      id   = fmc_network.inside.id
      name = fmc_network.inside.name
    },
    {
      id   = fmc_network.dmz.id
      name = fmc_network.dmz.name
    },
  ]
}


# ---------------------------------------------------------------------------
# 5. Custom port object + port group
# ---------------------------------------------------------------------------
# A custom application port (e.g. TCP/8443) plus a group that bundles it.
# `protocol` takes the IANA protocol NAME ("TCP" or "UDP"); `port` is decimal.
#
# CHANGE: var.app_port_protocol and var.app_port_number.
# ---------------------------------------------------------------------------
resource "fmc_port" "app" {
  name        = "port-app"
  protocol    = upper(var.app_port_protocol)
  port        = tostring(var.app_port_number)
  description = "Custom application port (managed by OpenTofu)"
}

# Port group members reference Protocol Port objects by id + type.
resource "fmc_port_group" "app" {
  name        = "grp-app-ports"
  description = "Application ports group (managed by OpenTofu)"

  objects = [
    {
      id   = fmc_port.app.id
      type = "ProtocolPortObject"
    },
  ]
}


# ---------------------------------------------------------------------------
# 6. Access control policy
# ---------------------------------------------------------------------------
# The container for the rules in section 7. default_action is what happens to
# traffic matching NO rule -- BLOCK is the secure deny-by-default.
#
# NOTE: this template manages the policy and its rules in ONE place. We set
# manage_rules = false here so this resource owns ONLY the policy/default
# action, and the separate fmc_access_rules resource (section 7) owns the
# ordered rule list. That separation keeps rule ordering explicit.
#
# CHANGE: var.access_policy_name and var.default_action.
# ---------------------------------------------------------------------------
resource "fmc_access_control_policy" "this" {
  name           = var.access_policy_name
  description    = "Edge access control policy (managed by OpenTofu)"
  default_action = var.default_action

  # Log connections that hit the default action, and send those events to FMC,
  # so denied traffic is visible for troubleshooting/audit.
  default_action_log_connection_end = true
  default_action_send_events_to_fmc = true

  # Let fmc_access_rules (section 7) own the ordered rule list instead of this
  # resource. Avoids two resources fighting over the same rules.
  manage_rules = false
}


# ---------------------------------------------------------------------------
# 7. Access rules  (ORDERED -- first match wins)
# ---------------------------------------------------------------------------
# This single resource owns the policy's ordered rule list. The ORDER of the
# `items` list below IS the order rules are evaluated. Put specific rules above
# broad ones. Anything not matched falls through to the policy default_action.
#
# Rules created (in order):
#   1. inside -> dmz on the custom app port, to the DMZ server  (ALLOW)
#   2. inside -> outside web (HTTP/HTTPS via literals)          (ALLOW)
#   3. (implicit) everything else -> policy default_action      (BLOCK)
#
# CHANGE: reorder/add items; adjust zones, networks, and ports.
# ---------------------------------------------------------------------------
resource "fmc_access_rules" "this" {
  access_control_policy_id = fmc_access_control_policy.this.id

  items = [
    # --- Rule 1: inside hosts may reach the DMZ app server on the app port ---
    {
      name   = "allow-inside-to-dmz-app"
      action = "ALLOW"

      source_zones = [
        { id = data.fmc_security_zone.inside.id },
      ]
      destination_zones = [
        { id = data.fmc_security_zone.dmz.id },
      ]

      # Source = the inside network object (type "Network").
      source_network_objects = [
        {
          id   = fmc_network.inside.id
          type = "Network"
        },
      ]

      # Destination = the DMZ server host object (type "Host").
      destination_network_objects = [
        {
          id   = fmc_host.dmz_server.id
          type = "Host"
        },
      ]

      # Destination service = our custom application port object.
      destination_port_objects = [
        { id = fmc_port.app.id },
      ]

      log_connection_begin = false
      log_connection_end   = true
      send_events_to_fmc   = true
    },

    # --- Rule 2: inside hosts may browse the web (HTTP/HTTPS) outbound ---
    {
      name   = "allow-inside-to-outside-web"
      action = "ALLOW"

      source_zones = [
        { id = data.fmc_security_zone.inside.id },
      ]
      destination_zones = [
        { id = data.fmc_security_zone.outside.id },
      ]

      source_network_objects = [
        {
          id   = fmc_network.inside.id
          type = "Network"
        },
      ]

      # Web ports as literals (protocol "6" = TCP; 80 = HTTP, 443 = HTTPS).
      destination_port_literals = [
        {
          type     = "PortLiteral"
          protocol = "6"
          port     = "80"
        },
        {
          type     = "PortLiteral"
          protocol = "6"
          port     = "443"
        },
      ]

      log_connection_begin = false
      log_connection_end   = true
      send_events_to_fmc   = true
    },

    # NOTE: there is no explicit "deny the rest" item -- the policy
    # default_action (section 6, default BLOCK) drops anything not matched.
  ]
}


# ---------------------------------------------------------------------------
# 8. (OPTIONAL) NAT policy  --  follow-on, mostly commented out
# ---------------------------------------------------------------------------
# An empty FTD NAT policy is created so you have a container to build on. We
# set manage_rules = false so this resource owns only the policy shell and
# applies cleanly; the rule examples below are commented out because manual/
# auto NAT rules reference objects and options specific to your topology.
#
# To use NAT:
#   1. Assign this NAT policy to the device in FMC (Devices > NAT).
#   2. Set manage_rules = true and uncomment the manual_nat_rules example,
#      pointing original_source_id / translated_source_id at real object ids
#      (e.g. fmc_network.inside.id and a "translated" pool/host object).
#   3. Deploy (section 9).
# ---------------------------------------------------------------------------
resource "fmc_ftd_nat_policy" "this" {
  name        = "tofu-edge-nat"
  description = "Edge NAT policy shell (managed by OpenTofu)"

  # Keep this resource from managing rules until you are ready (see above).
  manage_rules = false

  # ---- EXAMPLE manual NAT rule (commented out) ----
  # Set manage_rules = true above, then uncomment and adjust:
  #
  # manual_nat_rules = [
  #   {
  #     description          = "Static source NAT for inside subnet"
  #     enabled              = true
  #     section              = "BEFORE_AUTO"   # BEFORE_AUTO | AFTER_AUTO
  #     nat_type             = "STATIC"        # STATIC | DYNAMIC
  #     fall_through         = false
  #     original_source_id   = fmc_network.inside.id
  #     translated_source_id = fmc_host.dmz_server.id  # replace with your NAT/pool object id
  #   },
  # ]
}


# ---------------------------------------------------------------------------
# 8b. (OUT OF SCOPE) Interface / management-access changes
# ---------------------------------------------------------------------------
#  Interface IP changes, management access lists, and similar device-plane
#  changes are NOT managed by this template. They are the easiest way to lock
#  yourself out of the FTD/FMC. If you add them later, COMMENT THEM OUT by
#  default, gate them behind an explicit opt-in variable, and keep out-of-band
#  (console / management) access while you apply + deploy.
# ---------------------------------------------------------------------------


# ---------------------------------------------------------------------------
# 9. Deploy pending changes to the FTD  (opt-in)
# ---------------------------------------------------------------------------
# FMC changes are INERT until deployed. This resource pushes them to the FTD.
# It is gated by var.enable_deploy (default false) so it never runs by
# accident -- a deploy BRIEFLY affects the data plane.
#
# We use count so the deploy resource only exists when enabled, and depend_on
# the policy + rules + NAT so the push always happens LAST (after everything
# is staged on the FMC).
#
# REMINDER: the access control policy must be ASSIGNED to var.device_name in
# FMC for the deploy to actually push these rules to the device.
#
# CHANGE: flip var.enable_deploy to true once your plan + FMC preview look
# right; adjust var.deployment_note / var.deploy_ignore_warning as needed.
# ---------------------------------------------------------------------------
resource "fmc_device_deploy" "this" {
  count = var.enable_deploy ? 1 : 0

  # Deploy to the FTD we resolved by name (no hardcoded UUID).
  device_id_list = [data.fmc_device.this.id]

  # Proceed despite non-blocking FMC warnings only when explicitly allowed.
  ignore_warning = var.deploy_ignore_warning

  # Note shown in FMC's deployment history.
  deployment_note = var.deployment_note

  # Make sure everything is staged before we push to the device.
  depends_on = [
    fmc_access_control_policy.this,
    fmc_access_rules.this,
    fmc_ftd_nat_policy.this,
  ]
}
