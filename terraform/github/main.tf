# -----------------------------------------------------------------------------
# GitHub: only public repositories are managed here.
# Private repositories are on purpose not in this code (names would be public, and
# plan output of a public repository is public too).
# -----------------------------------------------------------------------------

resource "github_repository" "homelab" {
  name        = "homelab"
  description = "Single-node Talos Kubernetes homelab, GitOps with Argo CD"
  visibility  = "public"

  has_issues      = true
  has_wiki        = false
  has_projects    = false
  has_discussions = false

  # The owner commits straight to main, so squash is the only merge style kept for PRs
  allow_squash_merge     = true
  allow_merge_commit     = false
  allow_rebase_merge     = false
  allow_auto_merge       = false
  delete_branch_on_merge = true

  squash_merge_commit_title   = "PR_TITLE"
  squash_merge_commit_message = "PR_BODY"

  security_and_analysis {
    secret_scanning {
      status = "enabled"
    }
    secret_scanning_push_protection {
      status = "enabled"
    }
  }
}

# Dependabot alerts. The vulnerability_alerts argument of github_repository is deprecated.
resource "github_repository_vulnerability_alerts" "homelab" {
  repository = github_repository.homelab.name
  enabled    = true
}

# Frozen repository. Only the archived flag is managed: an archived repository is read only.
resource "github_repository" "home_infra" {
  name       = "home-infra"
  visibility = "public"
  archived   = true

  lifecycle {
    ignore_changes = [
      description, has_issues, has_projects, has_wiki, has_discussions, topics,
      allow_merge_commit, allow_rebase_merge, allow_squash_merge, allow_auto_merge,
      delete_branch_on_merge, security_and_analysis,
      squash_merge_commit_title, squash_merge_commit_message,
      merge_commit_title, merge_commit_message, ignore_vulnerability_alerts_during_read,
    ]
  }
}

# No force push, no deletion, linear history on main. Pull requests are not required.
resource "github_repository_ruleset" "main" {
  repository  = github_repository.homelab.name
  name        = "protect-main"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion                = true
    non_fast_forward        = true
    required_linear_history = true
  }
}

# Used by the Terraform apply identity of Azure (OIDC subject environment:production).
resource "github_repository_environment" "production" {
  repository  = github_repository.homelab.name
  environment = "production"

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "production_main" {
  repository     = github_repository.homelab.name
  environment    = github_repository_environment.production.environment
  branch_pattern = "main"
}
