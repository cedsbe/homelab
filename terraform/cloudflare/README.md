# Cloudflare

DNS records, Email Routing and a few zone settings for `ghiot.be`, `ghiot.ca`, `ghiot.net`
and `hlbear.xyz`. State key: `cloudflare.tfstate`.

- Secrets: `secrets.sops.env` (API token, private records, email routing rules).
- Run with `task tf:plan DIR=cloudflare`.
- Zones are looked up by name, not managed as resources.
- DNSSEC is not managed yet (needs the DS record at the registrar).
