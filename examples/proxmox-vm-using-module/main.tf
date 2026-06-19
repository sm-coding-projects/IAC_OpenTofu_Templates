# main.tf
#
# This example CONSUMES the reusable module at ../../modules/proxmox-vm.
# It demonstrates real module reuse: the module is called ONCE PER ENTRY in
# the var.vms map via for_each, so a single block deploys many VMs.
#
# Shared inputs (node_name, template_id, ssh_public_keys, username) are the
# same for every VM. Per-VM inputs (cores, memory, ipv4_address, ...) come
# from each map value. Anything a map value omits inherits the module default
# (thanks to the optional() defaults declared in variables.tf).

module "vm" {
  source = "../../modules/proxmox-vm" # local path to the module in this repo

  # for_each turns this one block into one module instance per VM. The map key
  # (e.g. "web-01") becomes each.key and is reused as the VM display name.
  for_each = var.vms

  # --- Identity (key-derived) --------------------------------------------
  vm_name = each.key

  # --- Shared placement / source -----------------------------------------
  node_name   = var.node_name   # same Proxmox node for all VMs
  template_id = var.template_id # clone every VM from this template

  # --- Per-VM sizing (from the map value, with module defaults) ----------
  cores     = each.value.cores
  memory    = each.value.memory
  disk_size = each.value.disk_size

  # --- Per-VM networking -------------------------------------------------
  ipv4_address = each.value.ipv4_address # "dhcp" or a static CIDR
  ipv4_gateway = each.value.ipv4_gateway # null for DHCP
  vlan_id      = each.value.vlan_id      # null = untagged

  # --- Per-VM metadata / lifecycle ---------------------------------------
  tags    = each.value.tags
  started = each.value.started

  # --- Shared cloud-init access ------------------------------------------
  # The same SSH keys are injected into every VM so you can log in right away.
  ssh_public_keys = var.ssh_public_keys
}
