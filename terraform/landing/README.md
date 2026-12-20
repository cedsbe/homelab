# Landing page

Static Web App for `www.ghiot.be` (Free tier) and its resource group. The custom domain uses
a CNAME that lives in `terraform/cloudflare`. State key: `landing-static-web-app.tfstate`.

- Secrets: `secrets.sops.env` (`ARM_SUBSCRIPTION_ID`, `ARM_TENANT_ID`). Needs `az login`.
- Run with `task tf:plan DIR=landing`.
- The link to the GitHub repository `cedsbe/personal-landing-page` was made when the app was
  created and is ignored by Terraform (`ignore_changes`), so no GitHub token is needed here.
