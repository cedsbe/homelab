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

  # Every change goes through a pull request, squash is the only merge style. Auto-merge lets
  # GitHub merge a PR as soon as the required check is green.
  allow_squash_merge     = true
  allow_merge_commit     = false
  allow_rebase_merge     = false
  allow_auto_merge       = true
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

# main only changes through a pull request whose check "task lint:all" (job of the Lint workflow)
# is green. No approval is needed (one owner). No force push, no deletion, linear history.
#
# Bypass: the repository admin role, and only on a pull request ("pull_request" mode), so a
# red or broken Lint can still be merged in an emergency. A direct push to main is never
# possible. Use the bypass only when really required, for example when Lint itself is broken.
# GitHub records every bypass.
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

    pull_request {
      required_approving_review_count   = 0
      dismiss_stale_reviews_on_push     = false
      require_code_owner_review         = false
      require_last_push_approval        = false
      required_review_thread_resolution = false
    }

    required_status_checks {
      # Not strict: the branch does not have to be up to date, which avoids rebase churn
      strict_required_status_checks_policy = false

      required_check {
        context        = "task lint:all"
        integration_id = 15368 # GitHub Actions
      }
    }
  }

  bypass_actors {
    actor_id    = 5 # repository role: Admin
    actor_type  = "RepositoryRole"
    bypass_mode = "pull_request"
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

# Identifiers for the Claude review workflow (Workload Identity Federation, no stored key).
# They are not secrets: the IDs only work with a GitHub OIDC token of a pull_request run of this
# repository (federation rule homelab-claude-review in the Claude Console).
locals {
  # cspell:disable
  anthropic_variables = {
    ANTHROPIC_ORGANIZATION_ID    = "b260eea7-1d55-42cd-a8e7-29c93314662b"
    ANTHROPIC_FEDERATION_RULE_ID = "fdrl_0137V6QA4mkHxYFbH83WynUk"
    ANTHROPIC_WORKSPACE_ID       = "wrkspc_018v78FjCXMN4GeSbgSbZ9Rw" # workspace homelab-ci
  }
  # cspell:enable
}

resource "github_actions_variable" "anthropic" {
  for_each = local.anthropic_variables

  repository    = github_repository.homelab.name
  variable_name = each.key
  value         = each.value
}

# One-time import of the variables first created with gh variable set. Remove after the apply.
import {
  for_each = local.anthropic_variables

  to = github_actions_variable.anthropic[each.key]
  id = "homelab:${each.key}"
}
