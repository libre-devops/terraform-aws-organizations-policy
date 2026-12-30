<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Three policies attached to an OU made for them: a service control policy built from statements, a
service control policy given as a whole JSON document, and a resource control policy. The
environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it with
`just e2e complete`, which applies the stack then always destroys it.

It needs the management account of an organisation with service control policies and resource
control policies enabled.

The OU is empty, so the policies apply to no account. Move an account into it and they do.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.0.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.0.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_ou"></a> [ou](#module\_ou) | git::https://github.com/libre-devops/terraform-aws-organizational-unit.git | 47d59c6ef99993b03d0fcf2fb93c1b0cbd2093a0 |
| <a name="module_policy"></a> [policy](#module\_policy) | ../../ | n/a |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_organizations_organization.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/organizations_organization) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_attachments"></a> [attachments](#output\_attachments) | Map of policy name and target label, joined by a slash, to the policy\_id and target\_id of that attachment. |
| <a name="output_contents"></a> [contents](#output\_contents) | Map of policy name to the policy the module wrote. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of policy name to id. |
<!-- END_TF_DOCS -->
