data "aws_organizations_organization" "current" {}

data "aws_partition" "current" {}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  ou_name         = "ou-${var.short}-${terraform.workspace}-policy-001"
  guardrails_name = "scp-${var.short}-${terraform.workspace}-guardrails"
  regions_name    = "scp-${var.short}-${terraform.workspace}-regions"
  tls_name        = "rcp-${var.short}-${terraform.workspace}-tls"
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
  source = "git::https://github.com/libre-devops/terraform-aws-organizational-unit.git?ref=47d59c6ef99993b03d0fcf2fb93c1b0cbd2093a0"

  parent_id = data.aws_organizations_organization.current.roots[0].id
  tags      = module.tags.tags

  organizational_units = {
    (local.ou_name) = {}
  }
}

# Complete call: a service control policy from statements, one from a whole policy, and a resource
# control policy, all attached to the OU above.
module "policy" {
  source = "../../"

  tags = module.tags.tags

  policies = {
    # Built from statements. Each one denies, on every resource, unless it says otherwise.
    (local.guardrails_name) = {
      description = "Keeps accounts in the organisation and their root users unused."

      statements = [
        {
          sid     = "DenyLeaveOrganization"
          actions = ["organizations:LeaveOrganization"]
        },
        {
          sid     = "DenyRootUser"
          actions = ["*"]

          conditions = [{
            test     = "ArnLike"
            variable = "aws:PrincipalArn"
            values   = ["arn:${data.aws_partition.current.partition}:iam::*:root"]
          }]
        },
      ]

      targets = { workloads = module.ou.ids[local.ou_name] }
      tags    = { Control = "Guardrails" }
    }

    # A whole policy as JSON. NotAction leaves a few global services alone. A real policy needs
    # every global service its accounts use.
    (local.regions_name) = {
      description = "Denies requests to every Region but two."

      content = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid    = "DenyOtherRegions"
          Effect = "Deny"
          NotAction = [
            "budgets:*",
            "cloudfront:*",
            "iam:*",
            "organizations:*",
            "route53:*",
            "sts:*",
            "support:*",
          ]
          Resource = "*"
          Condition = {
            StringNotEquals = {
              "aws:RequestedRegion" = [var.regions["euw2"], var.regions["euw1"]]
            }
          }
        }]
      })

      targets = { workloads = module.ou.ids[local.ou_name] }
      tags    = { Control = "Regions" }
    }

    # A resource control policy limits the buckets in the accounts, whoever sends the request. The
    # module adds the Principal that AWS asks for.
    (local.tls_name) = {
      type        = "RESOURCE_CONTROL_POLICY"
      description = "Denies requests to Amazon S3 sent without TLS."

      statements = [{
        sid     = "DenyInsecureTransport"
        actions = ["s3:*"]

        conditions = [{
          test     = "BoolIfExists"
          variable = "aws:SecureTransport"
          values   = ["false"]
        }]
      }]

      targets = { workloads = module.ou.ids[local.ou_name] }
      tags    = { Control = "Encryption in transit" }
    }
  }
}
