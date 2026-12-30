data "aws_organizations_organization" "current" {}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")
}

# Minimal call: one service control policy, required inputs only. It stops an account from leaving
# the organisation. The environment comes from the Terraform workspace (terraform.workspace), not a
# variable.
#
# It has no targets, so it changes nothing and the policies_have_a_target check warns: that is
# expected here. To put it in force on every member account, set
# targets = { root = data.aws_organizations_organization.current.roots[0].id }.
module "policy" {
  source = "../../"

  policies = {
    "scp-${var.short}-${terraform.workspace}-deny-leave" = {
      statements = [{ actions = ["organizations:LeaveOrganization"] }]
    }
  }
}
