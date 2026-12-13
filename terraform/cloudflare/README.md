Move the live Cloudflare config from `home-infra` here, keeping the same state key.
Add the wildcard record `*.k8s.ghiot.ca` -> Gateway IP (private).
Secrets: `secrets.sops.env`, run with `task tf:plan DIR=cloudflare`.
