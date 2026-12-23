terraform {
  required_version = "~> 1.15"

  required_providers {
    github = {
      source  = "integrations/github"
      version = "6.13.0"
    }
  }
}

# The token comes from the GITHUB_TOKEN environment variable, never from a file:
#   GITHUB_TOKEN=$(gh auth token) task tf:plan DIR=github
provider "github" {
  owner = "cedsbe"
}
