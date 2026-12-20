# -----------------------------------------------------------------------------
# Zones
# -----------------------------------------------------------------------------
# Zones are looked up by name, so no zone ID is kept in a secrets file. The zones
# themselves are not managed here (a destroyed zone would lose all its records).

data "cloudflare_zone" "this" {
  for_each = toset(["ghiot.be", "ghiot.ca", "ghiot.net", "hlbear.xyz"])

  filter = {
    name = each.key
  }
}

locals {
  zone_ids = { for name, zone in data.cloudflare_zone.this : name => zone.zone_id }
}
