<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest valid call to this module: one service control policy with the baseline guardrails.
The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it
with `just e2e minimal`, which applies the stack then always destroys it.

It needs the management account of an organisation with service control policies and resource
control policies enabled.

The policy has no target, so it changes nothing, and the `policies_have_a_target` check warns at
plan. That is expected here.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
| <a name="module_policy"></a> [policy](#module\_policy) | ../../ | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_organizations_organization.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/organizations_organization) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_contents"></a> [contents](#output\_contents) | Map of policy name to the policy the module wrote. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of policy name to id. |
| <a name="output_root_id"></a> [root\_id](#output\_root\_id) | Id of the organisation's root, which targets takes to attach a policy to the whole organisation. |
<!-- END_TF_DOCS -->
