# -----------------------------------------------------------------------------
# Zone settings
# -----------------------------------------------------------------------------
# Only the settings that differ from the Cloudflare defaults are managed.
# DNSSEC is not managed yet: it needs the DS record added at the registrar first.

locals {
  zone_settings = {
    always_use_https = "on"
    min_tls_version  = "1.2"
    ssl              = "full"
  }

  zone_setting_pairs = {
    for pair in setproduct(keys(data.cloudflare_zone.this), keys(local.zone_settings)) :
    "${pair[0]}_${pair[1]}" => {
      zone       = pair[0]
      setting_id = pair[1]
      value      = local.zone_settings[pair[1]]
    }
  }
}

resource "cloudflare_zone_setting" "this" {
  for_each = local.zone_setting_pairs

  zone_id    = local.zone_ids[each.value.zone]
  setting_id = each.value.setting_id
  value      = each.value.value
}
