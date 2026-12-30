data "aws_organizations_organization" "current" {}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")
}

# Minimal call: one service control policy with the baseline guardrails, required inputs only. No
# account leaves the organisation, no member account's root user does anything with its own
# credentials, and no IAM users or access keys are made. The environment comes from the Terraform
# workspace (terraform.workspace), not a variable.
#
# It has no targets, so it changes nothing and the policies_have_a_target check warns: that is
# expected here. To put it in force on every member account, set
# targets = { root = data.aws_organizations_organization.current.roots[0].id }.
module "policy" {
  source = "../../"

  policies = {
    "scp-${var.short}-${terraform.workspace}-guardrails" = {
      guardrails = {}
    }
  }
}
