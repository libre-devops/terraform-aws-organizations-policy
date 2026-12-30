data "aws_organizations_organization" "current" {}

data "aws_partition" "current" {}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  ou_name                  = "ou-${var.short}-${terraform.workspace}-policy-001"
  guardrails_name          = "scp-${var.short}-${terraform.workspace}-guardrails"
  trails_name              = "scp-${var.short}-${terraform.workspace}-trails"
  buckets_name             = "scp-${var.short}-${terraform.workspace}-buckets"
  resource_guardrails_name = "rcp-${var.short}-${terraform.workspace}-guardrails"
}

module "tags" {
  source  = "libre-devops/tags/aws"
  version = "~> 6.0"

  environment = "prd"
  cost_centre = "1888/67"
  owner       = "platform@example.com"

  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo

  additional_tags = {
    Application = "terraform-aws-organizations-policy"
    ManagedBy   = "Terraform"
  }
}

# An empty OU to attach the policies to, so that they apply to no account.
module "ou" {
  # Pinned to a commit until the first release of the module is on the Terraform Registry.
  source = "git::https://github.com/libre-devops/terraform-aws-organizational-unit.git?ref=0245048081ad6fef56383e97c8fb5ab5b67ce2f1"

  parent_id = data.aws_organizations_organization.current.roots[0].id
  tags      = module.tags.tags

  organizational_units = {
    (local.ou_name) = {}
  }
}

# Complete call: the guardrails of both types, a service control policy from statements and one from
# a whole policy, all attached to the OU above.
module "policy" {
  source = "../../"

  tags = module.tags.tags

  policies = {
    # The baseline guardrails, and requests to two Regions only. The module exempts the global
    # services from the Region rule.
    (local.guardrails_name) = {
      description = "Baseline guardrails, in two Regions."

      guardrails = {
        allowed_regions = [var.regions["euw2"], var.regions["euw1"]]
      }

      targets = { workloads = module.ou.ids[local.ou_name] }
      tags    = { Control = "Guardrails" }
    }

    # Statements of your own. Each one denies, on every resource, unless it says otherwise.
    (local.trails_name) = {
      description = "Keeps the CloudTrail trails of the accounts running."

      statements = [{
        sid     = "DenyStoppingTrails"
        actions = ["cloudtrail:DeleteTrail", "cloudtrail:StopLogging"]
      }]

      targets = { workloads = module.ou.ids[local.ou_name] }
      tags    = { Control = "Audit" }
    }

    # A whole policy as JSON, for what statements does not write: here, NotResource.
    (local.buckets_name) = {
      description = "Denies deleting any bucket but the temporary ones."

      content = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid         = "DenyDeletingBuckets"
          Effect      = "Deny"
          Action      = "s3:DeleteBucket"
          NotResource = "arn:${data.aws_partition.current.partition}:s3:::tmp-*"
        }]
      })

      targets = { workloads = module.ou.ids[local.ou_name] }
      tags    = { Control = "Data" }
    }

    # The guardrails of a resource control policy: TLS only, whoever sends the request.
    (local.resource_guardrails_name) = {
      type        = "RESOURCE_CONTROL_POLICY"
      description = "Baseline guardrails for resources."
      guardrails  = {}

      targets = { workloads = module.ou.ids[local.ou_name] }
      tags    = { Control = "Encryption in transit" }
    }
  }
}
