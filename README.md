<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AWS Organizations Policy

AWS Organizations policies keyed by name, with their attachments: service control policies, resource
control policies and the other types.

[![CI](https://github.com/libre-devops/terraform-aws-organizations-policy/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-aws-organizations-policy/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-aws-organizations-policy?sort=semver&label=release)](https://github.com/libre-devops/terraform-aws-organizations-policy/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-aws-organizations-policy)](./LICENSE)

---

## Overview

An AWS Organizations policy sets rules for the accounts of an organisation. A service control policy
limits what the users and roles in the accounts may do. A resource control policy limits what anyone
may do to the resources in them. Neither grants anything: access still comes from IAM. The other
types, such as tag policies and backup policies, each have a language of their own.

### Guardrails

`guardrails = {}` writes the well-known rules for you. A policy uses the guardrails of its own type
and ignores the others. Each one can be turned off, and the module warns at plan when one that is on
by default is off.

| Guardrail | Type | Default | What it writes |
|-----------|------|---------|----------------|
| `deny_leaving_organization` | Service control policy | `true` | `Deny` on `organizations:LeaveOrganization`. |
| `deny_root_user` | Service control policy | `true` | `Deny` on every action by the root user of a member account, signed in with its own credentials. |
| `deny_iam_users_and_access_keys` | Service control policy | `true` | `Deny` on `iam:CreateUser` and `iam:CreateAccessKey`. |
| `allowed_regions` | Service control policy | `[]`, which is off | `Deny` on requests to any other Region, except for `region_exempt_actions`. |
| `require_tls` | Resource control policy | `true` | `Deny` on requests sent without TLS, for `require_tls_services`. |

**Try a policy on an OU with one or two accounts in it before you attach it to the root.** A wrong
`Deny` at the root locks every member account out of what it names. In practice:

- **Root user**: the
  [tasks that only the root user can do](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_root-user.html#root-user-tasks)
  stop for anyone who signs in as root, such as turning on MFA delete for an S3 bucket. The
  privileged sessions of
  [central root access](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_root-user-privileged-task.html)
  keep working: the statement leaves a request with
  [`aws:AssumedRoot`](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html#condition-keys-assumedroot)
  alone, so the management account can still do those tasks.
- **IAM users**: the users and keys that exist keep working, but
  [replacing an access key](https://docs.aws.amazon.com/IAM/latest/UserGuide/id-credentials-access-keys-update.html)
  makes a new one, so that stops. People and workloads use
  [roles and temporary credentials](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)
  instead.
- **Regions**: a global service answers from one Region, so it needs an exemption. Check the list
  below for the global services you use: a newer one may not be in it.

`region_exempt_actions` replaces this list, which is the one in the
[AWS Region example](https://github.com/aws-samples/service-control-policy-examples/blob/main/Region-controls/Deny-access-to-AWS-based-on-the-requested-AWS-region.json):

```text
a4b:*, acm:*, aws-marketplace-management:*, aws-marketplace:*, aws-portal:*, budgets:*, ce:*,
chime:*, cloudfront:*, config:*, cur:*, directconnect:*, ec2:DescribeRegions,
ec2:DescribeTransitGateways, ec2:DescribeVpnGateways, fms:*, globalaccelerator:*, health:*, iam:*,
importexport:*, kms:*, mobileanalytics:*, networkmanager:*, organizations:*, pricing:*, route53:*,
route53domains:*, route53-recovery-cluster:*, route53-recovery-control-config:*,
route53-recovery-readiness:*, s3:GetAccountPublic*, s3:ListAllMyBuckets,
s3:ListMultiRegionAccessPoints, s3:PutAccountPublic*, shield:*, sts:*, support:*,
trustedadvisor:*, waf-regional:*, waf:*, wafv2:*, wellarchitected:*
```

`require_tls_services` replaces this list, which is the one in the
[AWS HTTPS example](https://github.com/aws-samples/resource-control-policy-examples/blob/main/Restrict-resource-access-patterns/Restrict-access-to-only-HTTPS-connections-to-your-resources.json):

```text
s3, sts, kms, sqs, secretsmanager, cognito-identity, cognito-idp, logs, dynamodb, ecr, aoss
```

### Defaults and outputs

The key of the `policies` map is the policy's name, and each policy is built with these defaults:

| Setting | Default | Why |
|---------|---------|-----|
| `guardrails` | unset | The module writes only the rules you ask for. |
| `type` | `SERVICE_CONTROL_POLICY` | The provider's default too. |
| `effect` of a statement | `Deny` | A guardrail refuses. `Allow` grants nothing in a service control policy, and AWS does not take it in a resource control policy. |
| `resources` of a statement | `["*"]` | The rule holds for every resource. |
| `targets` | none | A policy does nothing until it is attached, so you say where. The module warns at plan when a policy has no target. |
| `skip_destroy`, `attachment_skip_destroy` | unset | `terraform destroy` detaches the policy and deletes it. |

The outputs are maps by policy name: `ids`, `arns`, `contents` (the JSON that was written), `tags`,
and `policies` for the full resources. `attachments` is keyed by `<policy name>/<target label>`. An
ARN holds the account id of the management account, so `ids` is the safer one to print.

### Before you start

Run the module from the organisation's management account, or from a member account that is a
delegated administrator for Organizations. The policy type must be enabled on the organisation
first: that is `enabled_policy_types` of
[terraform-aws-organization](https://github.com/libre-devops/terraform-aws-organization), which
turns on service control policies and resource control policies by default. Organizations is a
global service, so the module has no `region` input.

### Writing a policy

`statements` adds rules of your own to a service control policy or a resource control policy, after
the guardrails if it has any. Each statement takes `actions` or `not_actions`, `resources` and
`conditions`. `content` takes a whole policy as a JSON string, for any type and for what
`statements` does not write, such as `NotResource`. It is used on its own.

The two types take different statements, and the module checks this at plan:

| | Service control policy | Resource control policy |
|---|---|---|
| `effect` | `Deny` or `Allow` | `Deny` only |
| `Allow` statements | `resources = ["*"]` only | not taken |
| `actions` | any, `*` included | a service in each, such as `s3:*` |
| `not_actions` | yes | no |
| `Principal` | not taken | always `*`, which the module writes |

See the syntax of
[service control policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_syntax.html)
and of
[resource control policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_rcps_syntax.html).
Resource control policies cover
[some AWS services only](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_rcps.html#rcp-supported-services).

### Targets

`targets` maps a label of your choice to the id of a root, an OU or an account. The policy applies
to everything below its target. The label is what Terraform tracks, so the id may come from an OU
made in the same apply.

Service control policies never restrict the management account, and resource control policies do not
cover its resources; the other types do reach it. Service-linked roles are outside both. The root
user of a member account is not: a service control policy restricts it like any other user.

### Limits

| | Service control policy | Resource control policy |
|---|---|---|
| Size | 10,240 characters | 5,120 characters |
| Attached to one root, OU or account | 10 | 5, of which AWS's own `RCPFullAWSAccess` is one |

The module checks the size at plan. White space counts: `statements` writes none, and
`jsonencode(jsondecode(file("policy.json")))` takes it out of a file. The other types have limits of
their own: see
[quotas for AWS Organizations](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_reference_limits.html).

A name is used once for each type in the whole organisation. A second stack that makes a policy of
the same name and type fails at apply with `DuplicatePolicyException`.

Before version 6.73.0 of the aws provider, a plan can keep showing a change in `content` when AWS
returns the parts of a statement in another order. Use 6.73.0 or later if you see it.

### Deleting a policy

AWS does not delete a policy that is attached, so `terraform destroy` detaches it first. While
service control policies are enabled, every root, OU and account must keep at least one attached.
AWS attaches `FullAWSAccess` for that, and the last one cannot be detached. If you took
`FullAWSAccess` away, set `skip_destroy` and `attachment_skip_destroy` on the policy that replaced
it: Terraform then forgets the policy and leaves it in force.

### Cost

AWS Organizations has no charge of its own, and neither do its policies. See the
[AWS Organizations FAQs](https://aws.amazon.com/organizations/faqs/).

## Azure equivalent

| Azure | AWS | Notes |
|-------|-----|-------|
| Azure Policy (deny effect) assigned to a management group | Service control policy | Says what principals in member accounts may do at most. It grants nothing. |
| None | Resource control policy | Limits what anyone may do to the resources of member accounts. |
| Azure Policy (tag rules) | Tag policy | Pass the policy through `content`. |
| Azure Policy assignment | Policy attachment | `targets`. |
| Azure RBAC | AWS IAM | Not in this module. |

Libre DevOps Azure module: [terraform-azurerm-policy](https://github.com/libre-devops/terraform-azurerm-policy).

## Usage

```hcl
module "policy" {
  source  = "libre-devops/organizations-policy/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  policies = {
    "scp-ldo-prd-guardrails" = {
      guardrails = {}
      targets    = { workloads = module.ou.ids["workloads"] }
    }
  }
}
```

Two Regions only with a statement of your own, the guardrails of a resource control policy, and a
tag policy from a file:

```hcl
  policies = {
    "scp-ldo-prd-guardrails" = {
      guardrails = { allowed_regions = ["eu-west-2", "eu-west-1"] }
      statements = [{ actions = ["cloudtrail:DeleteTrail", "cloudtrail:StopLogging"] }]
      targets    = { workloads = module.ou.ids["workloads"] }
    }

    "rcp-ldo-prd-guardrails" = {
      type       = "RESOURCE_CONTROL_POLICY"
      guardrails = {}
      targets    = { workloads = module.ou.ids["workloads"] }
    }

    "tag-ldo-prd-cost-centre" = {
      type    = "TAG_POLICY"
      content = jsonencode(jsondecode(file("${path.module}/cost-centre.json")))
      targets = { workloads = module.ou.ids["workloads"] }
    }
  }
```

## Examples

- [`examples/minimal`](./examples/minimal) - one service control policy with the baseline
  guardrails, required inputs only.
- [`examples/complete`](./examples/complete) - the guardrails of both types with two Regions
  allowed, a service control policy from statements and one from a whole policy, attached to an
  empty OU.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-aws` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, and `just docs` (the plan/apply/destroy
recipes mirror the action; `just e2e` applies an example then always destroys it, defaulting to
`minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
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

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_organizations_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy) | resource |
| [aws_organizations_policy_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/organizations_policy_attachment) | resource |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_policies"></a> [policies](#input\_policies) | AWS Organizations policies to create, keyed by policy name (1 to 128 characters), each with the<br/>roots, OUs and accounts it is attached to.<br/><br/>type is SERVICE\_CONTROL\_POLICY when unset. It also takes RESOURCE\_CONTROL\_POLICY, TAG\_POLICY,<br/>BACKUP\_POLICY and the other types the provider knows. The type must be enabled on the<br/>organisation first. Changing it replaces the policy.<br/><br/>Give the policy itself with guardrails, statements or both, or with content on its own:<br/>- guardrails: statements the module writes, for a service control policy or a resource control<br/>  policy. guardrails = {} turns on the baseline of the policy's type, and each one can be set to<br/>  false. The fields of the other type are ignored.<br/>- statements: your own, for the same two types, written after the guardrails. Each statement<br/>  takes actions or not\_actions, with optional sid, effect (Deny), resources (["*"], which is<br/>  everything) and conditions. Conditions with the same test and variable are joined. The module<br/>  adds the Principal that a resource control policy must have.<br/>- content: the whole policy as a JSON string, for any type. It is written as given, white space<br/>  included, which counts against the size limit: use jsonencode.<br/><br/>The guardrails of a service control policy:<br/>- deny\_leaving\_organization (true): no account leaves the organisation.<br/>- deny\_root\_user (true): the root user of a member account can do nothing with its own<br/>  credentials. Root sessions from the management account (central root access) still work.<br/>- deny\_iam\_users\_and\_access\_keys (true): no new IAM users and no new access keys.<br/>- allowed\_regions ([], which is off): requests to any other Region are denied, except for<br/>  region\_exempt\_actions. Unset, those are the global services in the README; a value replaces<br/>  that list.<br/><br/>The guardrails of a resource control policy:<br/>- require\_tls (true): requests sent without TLS are denied, for require\_tls\_services. Unset,<br/>  those are the services in the README; a value replaces that list. Give service prefixes, such<br/>  as s3.<br/><br/>Allow in a service control policy grants nothing. It says what the accounts below may be allowed<br/>to do, and takes resources = ["*"] only. A resource control policy statement always denies, and<br/>names a service in each action (s3:*): it takes neither not\_actions nor the action * on its own.<br/><br/>A service control policy is at most 10,240 characters and a resource control policy 5,120.<br/><br/>targets says what the policy is attached to, as a map of label to id: a root (r-...), an OU<br/>(ou-...) or a 12 digit account id. The label is yours to choose. It names the attachment in the<br/>state and in the attachments output, so changing it attaches the policy again. A policy with no<br/>targets changes nothing.<br/><br/>skip\_destroy leaves the policy in AWS when Terraform destroys it, and attachment\_skip\_destroy<br/>leaves it attached. Set both to keep a policy in force: AWS does not delete a policy that is<br/>attached.<br/><br/>tags are added to the module's tags. description takes up to 512 characters. | <pre>map(object({<br/>    type        = optional(string, "SERVICE_CONTROL_POLICY")<br/>    description = optional(string)<br/>    content     = optional(string)<br/><br/>    guardrails = optional(object({<br/>      deny_leaving_organization      = optional(bool, true)<br/>      deny_root_user                 = optional(bool, true)<br/>      deny_iam_users_and_access_keys = optional(bool, true)<br/>      allowed_regions                = optional(list(string), [])<br/>      region_exempt_actions          = optional(list(string))<br/><br/>      require_tls          = optional(bool, true)<br/>      require_tls_services = optional(list(string))<br/>    }))<br/><br/>    statements = optional(list(object({<br/>      sid         = optional(string)<br/>      effect      = optional(string, "Deny")<br/>      actions     = optional(list(string))<br/>      not_actions = optional(list(string))<br/>      resources   = optional(list(string), ["*"])<br/>      conditions = optional(list(object({<br/>        test     = string<br/>        variable = string<br/>        values   = list(string)<br/>      })), [])<br/>    })), [])<br/><br/>    targets = optional(map(string), {})<br/><br/>    skip_destroy            = optional(bool)<br/>    attachment_skip_destroy = optional(bool)<br/><br/>    tags = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the policies. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_arns"></a> [arns](#output\_arns) | Map of policy name to ARN. The ARN holds the account id of the organisation's management account. |
| <a name="output_attachments"></a> [attachments](#output\_attachments) | Map of policy name and target label, joined by a slash, to the policy\_id and target\_id of that attachment. |
| <a name="output_contents"></a> [contents](#output\_contents) | Map of policy name to the policy the module wrote, as JSON. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of policy name to id (p-...). |
| <a name="output_policies"></a> [policies](#output\_policies) | The full aws\_organizations\_policy resources, keyed by name. |
| <a name="output_tags"></a> [tags](#output\_tags) | Map of policy name to the tags on the policy. |
<!-- END_TF_DOCS -->
