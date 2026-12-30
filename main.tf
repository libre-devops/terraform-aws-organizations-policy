# Organizations policies keyed by name, with their attachments. A service control policy or a
# resource control policy is built from guardrails, which the module writes, and from statements of
# your own. A policy of any type can be a whole JSON document in content instead. A policy does
# nothing until it has a target. Organizations is a global service, so nothing here takes a region.

# The partition is in the provider already, so this asks AWS nothing.
data "aws_partition" "current" {}

locals {
  # From the Region example in https://github.com/aws-samples/service-control-policy-examples
  region_exempt_actions = [
    "a4b:*",
    "acm:*",
    "aws-marketplace-management:*",
    "aws-marketplace:*",
    "aws-portal:*",
    "budgets:*",
    "ce:*",
    "chime:*",
    "cloudfront:*",
    "config:*",
    "cur:*",
    "directconnect:*",
    "ec2:DescribeRegions",
    "ec2:DescribeTransitGateways",
    "ec2:DescribeVpnGateways",
    "fms:*",
    "globalaccelerator:*",
    "health:*",
    "iam:*",
    "importexport:*",
    "kms:*",
    "mobileanalytics:*",
    "networkmanager:*",
    "organizations:*",
    "pricing:*",
    "route53:*",
    "route53domains:*",
    "route53-recovery-cluster:*",
    "route53-recovery-control-config:*",
    "route53-recovery-readiness:*",
    "s3:GetAccountPublic*",
    "s3:ListAllMyBuckets",
    "s3:ListMultiRegionAccessPoints",
    "s3:PutAccountPublic*",
    "shield:*",
    "sts:*",
    "support:*",
    "trustedadvisor:*",
    "waf-regional:*",
    "waf:*",
    "wafv2:*",
    "wellarchitected:*",
  ]

  # From the HTTPS example in https://github.com/aws-samples/resource-control-policy-examples
  require_tls_services = [
    "s3",
    "sts",
    "kms",
    "sqs",
    "secretsmanager",
    "cognito-identity",
    "cognito-idp",
    "logs",
    "dynamodb",
    "ecr",
    "aoss",
  ]

  # The statements the guardrails of each policy write, in the same shape as statements. Only the
  # guardrails of the policy's own type are used.
  guardrail_statements = {
    for name, p in var.policies : name => flatten([
      for g in p.guardrails == null ? [] : [p.guardrails] : [
        for guardrail in [
          {
            on          = p.type == "SERVICE_CONTROL_POLICY" && g.deny_leaving_organization
            sid         = "DenyLeavingOrganization"
            actions     = ["organizations:LeaveOrganization"]
            not_actions = null
            conditions  = []
          },
          {
            on          = p.type == "SERVICE_CONTROL_POLICY" && g.deny_root_user
            sid         = "DenyRootUser"
            actions     = ["*"]
            not_actions = null
            # The second condition leaves the management account's root sessions alone
            # (sts:AssumeRoot), which is how the few root-only tasks are still done.
            conditions = [
              {
                test     = "ArnLike"
                variable = "aws:PrincipalArn"
                values   = ["arn:${data.aws_partition.current.partition}:iam::*:root"]
              },
              {
                test     = "Null"
                variable = "aws:AssumedRoot"
                values   = ["true"]
              },
            ]
          },
          {
            on          = p.type == "SERVICE_CONTROL_POLICY" && g.deny_iam_users_and_access_keys
            sid         = "DenyIamUsersAndAccessKeys"
            actions     = ["iam:CreateUser", "iam:CreateAccessKey"]
            not_actions = null
            conditions  = []
          },
          {
            on          = p.type == "SERVICE_CONTROL_POLICY" && length(g.allowed_regions) > 0
            sid         = "DenyOtherRegions"
            actions     = null
            not_actions = g.region_exempt_actions == null ? local.region_exempt_actions : g.region_exempt_actions
            conditions = [{
              test     = "StringNotEquals"
              variable = "aws:RequestedRegion"
              values   = g.allowed_regions
            }]
          },
          {
            on          = p.type == "RESOURCE_CONTROL_POLICY" && g.require_tls
            sid         = "DenyInsecureTransport"
            actions     = [for service in g.require_tls_services == null ? local.require_tls_services : g.require_tls_services : "${service}:*"]
            not_actions = null
            conditions = [{
              test     = "BoolIfExists"
              variable = "aws:SecureTransport"
              values   = ["false"]
            }]
          },
          ] : {
          sid         = guardrail.sid
          effect      = "Deny"
          actions     = guardrail.actions
          not_actions = guardrail.not_actions
          resources   = ["*"]
          conditions  = guardrail.conditions
        } if guardrail.on
      ]
    ])
  }

  # The two types that are written in the IAM policy language, which is what the builder writes, and
  # the most characters AWS takes for each.
  max_characters = {
    SERVICE_CONTROL_POLICY  = 10240
    RESOURCE_CONTROL_POLICY = 5120
  }

  # The guardrails come first, then the policy's own statements. jsonencode writes no white space,
  # and white space counts against the size limit.
  contents = {
    for name, p in var.policies : name => p.content != null ? p.content : jsonencode({
      Version = "2012-10-17"
      Statement = [
        for statement in concat(local.guardrail_statements[name], p.statements) : merge(
          statement.sid == null ? {} : { Sid = statement.sid },
          { Effect = statement.effect },
          # A resource control policy must name everyone as the principal. A service control policy
          # takes no Principal at all.
          p.type == "RESOURCE_CONTROL_POLICY" ? { Principal = "*" } : {},
          statement.actions == null ? {} : { Action = statement.actions },
          statement.not_actions == null ? {} : { NotAction = statement.not_actions },
          { Resource = statement.resources },
          length(statement.conditions) == 0 ? {} : {
            Condition = {
              for test in distinct(statement.conditions[*].test) : test => {
                for variable, values in { for c in statement.conditions : c.variable => c.values... if c.test == test } : variable => flatten(values)
              }
            }
          }
        )
      ]
    })
  }

  # One entry for each policy and target. The keys come from names and labels only, so they are
  # known at plan when a target is created in the same apply.
  attachments = merge([
    for name, p in var.policies : {
      for label, target_id in p.targets : "${name}/${label}" => {
        policy       = name
        target_id    = target_id
        skip_destroy = p.attachment_skip_destroy
      }
    }
  ]...)
}

resource "aws_organizations_policy" "this" {
  for_each = var.policies

  name        = each.key
  description = each.value.description
  type        = each.value.type
  content     = local.contents[each.key]

  skip_destroy = each.value.skip_destroy

  tags = merge(var.tags, each.value.tags)

  lifecycle {
    # AWS checks this only when the policy is written, so it is checked here at plan.
    precondition {
      condition     = length(local.contents[each.key]) <= lookup(local.max_characters, each.value.type, length(local.contents[each.key]))
      error_message = "${each.key} is ${length(local.contents[each.key])} characters long. A ${each.value.type} takes at most ${lookup(local.max_characters, each.value.type, 0)}, white space included."
    }
  }
}

# Each attachment reads the policy's id, so a destroy detaches a policy before it deletes it. AWS
# does not delete a policy that is attached.
resource "aws_organizations_policy_attachment" "this" {
  for_each = local.attachments

  policy_id = aws_organizations_policy.this[each.value.policy].id
  target_id = each.value.target_id

  skip_destroy = each.value.skip_destroy
}
