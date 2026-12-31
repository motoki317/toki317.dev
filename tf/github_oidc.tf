resource "google_iam_workload_identity_pool" "github_pool" {
  workload_identity_pool_id = "github-actions-pool"
  display_name              = "GitHub Actions Pool"
  description               = "Workload Identity Pool for GitHub Actions"
}

resource "google_iam_workload_identity_pool_provider" "github_provider" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github_pool.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-provider"
  display_name                       = "GitHub Provider"
  description                        = "OIDC provider for GitHub Actions"
  attribute_mapping = {
    "google.subject"             = "assertion.sub"
    "attribute.actor"            = "assertion.actor"
    "attribute.repository"       = "assertion.repository"
    "attribute.repository_owner" = "assertion.repository_owner"
  }
  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
  attribute_condition = "assertion.repository_owner == 'motoki317'"
}

locals {
  github_subject = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.github_pool.name}/subject/repo:motoki317/toki317.dev"
  tfstate_bucket = "projects/_/buckets/${google_storage_bucket.toki317-dev-tfstate.name}"
}

# Apply: main branch only. These roles cannot change the IAM of the project or
# the pool, so the owner applies a change to this file locally.
resource "google_project_iam_member" "github_apply" {
  for_each = toset(["roles/editor", "roles/storage.admin"])

  project = local.project-id
  role    = each.key
  member  = "${local.github_subject}:ref:refs/heads/main"
}

# Plan: pull requests only, read-only. roles/viewer would also open the backups.
resource "google_project_iam_member" "github_plan" {
  for_each = toset([
    "roles/browser",
    "roles/iam.workloadIdentityPoolViewer",
    "roles/storage.bucketViewer",
  ])

  project = local.project-id
  role    = each.key
  member  = "${local.github_subject}:pull_request"
}

resource "google_project_iam_member" "github_plan_state" {
  project = local.project-id
  role    = "roles/storage.objectViewer"
  member  = "${local.github_subject}:pull_request"

  condition {
    title      = "state-bucket"
    expression = "resource.name == \"${local.tfstate_bucket}\" || resource.name.startsWith(\"${local.tfstate_bucket}/objects/\")"
  }
}

resource "google_project_iam_member" "github_plan_lock" {
  project = local.project-id
  role    = "roles/storage.objectUser"
  member  = "${local.github_subject}:pull_request"

  condition {
    title      = "state-lock"
    expression = "resource.name == \"${local.tfstate_bucket}/objects/default.tflock\""
  }
}
