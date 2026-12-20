# -----------------------------------------------------------------------------
# Cloudflare Email Routing (ghiot.ca and ghiot.net)
# -----------------------------------------------------------------------------
# The MX, SPF and DKIM records that Email Routing creates are read only and owned
# by the settings resource, so they are not in dns_records.tf.
# Destination addresses are verified in the Cloudflare dashboard, not managed here.

locals {
  email_routing_zones = toset(["ghiot.ca", "ghiot.net"])
}

resource "cloudflare_email_routing_settings" "this" {
  for_each = local.email_routing_zones

  zone_id = local.zone_ids[each.key]
}

resource "cloudflare_email_routing_rule" "this" {
  for_each = var.email_routing_rules

  zone_id  = local.zone_ids[each.value.zone_name]
  name     = each.value.name
  enabled  = each.value.enabled
  priority = each.value.priority

  matchers = [{
    type  = "literal"
    field = "to"
    value = each.value.to
  }]

  actions = [{
    type  = "forward"
    value = each.value.forward_to
  }]
}

# Unknown addresses are rejected: the catch-all is disabled with the drop action.
resource "cloudflare_email_routing_catch_all" "this" {
  for_each = local.email_routing_zones

  zone_id = local.zone_ids[each.key]
  name    = ""
  enabled = false

  matchers = [{
    type = "all"
  }]

  actions = [{
    type = "drop"
  }]
}
