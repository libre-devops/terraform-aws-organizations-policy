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

Four policies attached to an OU made for them: the guardrails of a service control policy with the
Region rule on, a service control policy from statements, one given as a whole JSON document, and
the guardrails of a resource control policy. The environment comes from the Terraform workspace
(`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies the stack
then always destroys it.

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
  source = "git::https://github.com/libre-devops/terraform-aws-organizational-unit.git?ref=47d59c6ef99993b03d0fcf2fb93c1b0cbd2093a0"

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
