# Plan-time tests for the module. The aws provider is mocked, so no credentials and no cloud calls
# are needed:
#   terraform init -backend=false && terraform test

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }
}

variables {
  policies = {
    "scp-ldo-tst-deny-leave" = {
      statements = [{ actions = ["organizations:LeaveOrganization"] }]
      targets    = { workloads = "ou-ab12-cdef3456" }
    }
  }
}

# What the module builds from the required inputs only.
run "defaults" {
  command = plan

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].name == "scp-ldo-tst-deny-leave" && aws_organizations_policy.this["scp-ldo-tst-deny-leave"].type == "SERVICE_CONTROL_POLICY"
    error_message = "The policy's name should be the map key, and its type SERVICE_CONTROL_POLICY."
  }

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].content == "{\"Statement\":[{\"Action\":[\"organizations:LeaveOrganization\"],\"Effect\":\"Deny\",\"Resource\":[\"*\"]}],\"Version\":\"2012-10-17\"}"
    error_message = "A statement should deny on every resource, with no Sid, Principal or Condition, and the JSON should have no white space."
  }

  assert {
    condition     = length(aws_organizations_policy_attachment.this) == 1 && aws_organizations_policy_attachment.this["scp-ldo-tst-deny-leave/workloads"].target_id == "ou-ab12-cdef3456"
    error_message = "The policy should be attached to its one target, under <policy name>/<target label>."
  }

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].skip_destroy == null && aws_organizations_policy_attachment.this["scp-ldo-tst-deny-leave/workloads"].skip_destroy == null
    error_message = "skip_destroy should be unset on the policy and on the attachment, so that a destroy removes both."
  }

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].description == null
    error_message = "A policy with no description given should get none."
  }
}

run "settings_pass_through" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        description             = "Keeps accounts in the organisation."
        statements              = [{ actions = ["organizations:LeaveOrganization"] }]
        targets                 = { workloads = "ou-ab12-cdef3456" }
        skip_destroy            = true
        attachment_skip_destroy = true
      }
    }
  }

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].description == "Keeps accounts in the organisation."
    error_message = "description should pass through."
  }

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].skip_destroy == true && aws_organizations_policy_attachment.this["scp-ldo-tst-deny-leave/workloads"].skip_destroy == true
    error_message = "skip_destroy should reach the policy and attachment_skip_destroy the attachment."
  }
}

run "skip_destroy_is_set_on_its_own" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements   = [{ actions = ["organizations:LeaveOrganization"] }]
        targets      = { workloads = "ou-ab12-cdef3456" }
        skip_destroy = true
      }
    }
  }

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].skip_destroy == true && aws_organizations_policy_attachment.this["scp-ldo-tst-deny-leave/workloads"].skip_destroy == null
    error_message = "skip_destroy should not reach the attachment, which has attachment_skip_destroy."
  }
}

run "tags_are_merged" {
  command = plan

  variables {
    tags = { Environment = "tst", Owner = "platform" }
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
        tags       = { Control = "Guardrail", Owner = "security" }
      }
    }
  }

  assert {
    condition     = aws_organizations_policy.this["scp-ldo-tst-deny-leave"].tags == tomap({ Control = "Guardrail", Environment = "tst", Owner = "security" })
    error_message = "A policy's own tags should be merged over the module's tags."
  }

  assert {
    condition     = output.tags["scp-ldo-tst-deny-leave"] == tomap({ Control = "Guardrail", Environment = "tst", Owner = "security" })
    error_message = "The tags output should hold the tags on the policy."
  }
}

# What guardrails = {} writes, to the character.
run "guardrails_of_a_service_control_policy" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = {}
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = output.contents["scp-ldo-tst-guardrails"] == "{\"Statement\":[{\"Action\":[\"organizations:LeaveOrganization\"],\"Effect\":\"Deny\",\"Resource\":[\"*\"],\"Sid\":\"DenyLeavingOrganization\"},{\"Action\":[\"*\"],\"Condition\":{\"ArnLike\":{\"aws:PrincipalArn\":[\"arn:aws:iam::*:root\"]},\"Null\":{\"aws:AssumedRoot\":[\"true\"]}},\"Effect\":\"Deny\",\"Resource\":[\"*\"],\"Sid\":\"DenyRootUser\"},{\"Action\":[\"iam:CreateUser\",\"iam:CreateAccessKey\"],\"Effect\":\"Deny\",\"Resource\":[\"*\"],\"Sid\":\"DenyIamUsersAndAccessKeys\"}],\"Version\":\"2012-10-17\"}"
    error_message = "guardrails = {} should deny leaving the organisation, the root user but not a root session from the management account, and new IAM users and access keys, and nothing else."
  }
}

run "guardrails_of_a_resource_control_policy" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = {}
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = output.contents["rcp-ldo-tst-guardrails"] == "{\"Statement\":[{\"Action\":[\"s3:*\",\"sts:*\",\"kms:*\",\"sqs:*\",\"secretsmanager:*\",\"cognito-identity:*\",\"cognito-idp:*\",\"logs:*\",\"dynamodb:*\",\"ecr:*\",\"aoss:*\"],\"Condition\":{\"BoolIfExists\":{\"aws:SecureTransport\":[\"false\"]}},\"Effect\":\"Deny\",\"Principal\":\"*\",\"Resource\":[\"*\"],\"Sid\":\"DenyInsecureTransport\"}],\"Version\":\"2012-10-17\"}"
    error_message = "guardrails = {} should deny requests without TLS to the default services, and nothing else."
  }
}

run "root_user_guardrail_follows_the_partition" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-us-gov" }
  }

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = {}
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[1].Condition.ArnLike["aws:PrincipalArn"] == ["arn:aws-us-gov:iam::*:root"]
    error_message = "The root user ARN should be in the partition of the provider."
  }
}

run "deny_leaving_organization_can_be_turned_off" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { deny_leaving_organization = false }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [check.guardrails_are_on]

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyRootUser", "DenyIamUsersAndAccessKeys"]
    error_message = "deny_leaving_organization = false should leave out its own statement only."
  }
}

run "deny_root_user_can_be_turned_off" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { deny_root_user = false }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [check.guardrails_are_on]

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyLeavingOrganization", "DenyIamUsersAndAccessKeys"]
    error_message = "deny_root_user = false should leave out its own statement only."
  }
}

run "deny_iam_users_and_access_keys_can_be_turned_off" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { deny_iam_users_and_access_keys = false }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [check.guardrails_are_on]

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyLeavingOrganization", "DenyRootUser"]
    error_message = "deny_iam_users_and_access_keys = false should leave out its own statement only."
  }
}

run "allowed_regions_denies_the_others" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { allowed_regions = ["eu-west-2", "eu-west-1"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyLeavingOrganization", "DenyRootUser", "DenyIamUsersAndAccessKeys", "DenyOtherRegions"]
    error_message = "allowed_regions should add its statement after the baseline."
  }

  assert {
    condition     = jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[3].Effect == "Deny" && jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[3].Resource == ["*"] && jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[3].Condition.StringNotEquals["aws:RequestedRegion"] == ["eu-west-2", "eu-west-1"]
    error_message = "The statement should deny requests to every other Region."
  }

  assert {
    condition = !contains(keys(jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[3]), "Action") && jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[3].NotAction == [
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
    error_message = "The default exempt actions should be the whole list in the README, in NotAction."
  }
}

run "region_exempt_actions_replaces_the_list" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { allowed_regions = ["eu-west-2", "eu-west-1"], region_exempt_actions = ["iam:*", "sts:*"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[3].NotAction == ["iam:*", "sts:*"]
    error_message = "region_exempt_actions should replace the default list, not add to it."
  }
}

run "region_guardrail_on_its_own" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = {
          deny_leaving_organization      = false
          deny_root_user                 = false
          deny_iam_users_and_access_keys = false
          allowed_regions                = ["eu-west-2", "eu-west-1"]
        }
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [check.guardrails_are_on]

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyOtherRegions"]
    error_message = "allowed_regions should work with the baseline turned off."
  }
}

run "require_tls_services_replaces_the_list" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = { require_tls_services = ["s3", "sqs"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = jsondecode(output.contents["rcp-ldo-tst-guardrails"]).Statement[0].Action == ["s3:*", "sqs:*"]
    error_message = "require_tls_services should replace the default list, not add to it."
  }
}

run "guardrails_come_before_statements" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = {}
        statements = [{ sid = "ProtectTrails", actions = ["cloudtrail:StopLogging", "cloudtrail:DeleteTrail"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = {}
        statements = [{ sid = "ProtectSecrets", actions = ["secretsmanager:DeleteSecret"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyLeavingOrganization", "DenyRootUser", "DenyIamUsersAndAccessKeys", "ProtectTrails"]
    error_message = "The guardrails should come first, then the policy's own statements."
  }

  assert {
    condition     = [for s in jsondecode(output.contents["rcp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyInsecureTransport", "ProtectSecrets"] && alltrue([for s in jsondecode(output.contents["rcp-ldo-tst-guardrails"]).Statement : s.Principal == "*"])
    error_message = "A resource control policy should take both too, each with its Principal."
  }
}

run "no_guardrails_unless_asked_for" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-plain" = {
        statements = [{ sid = "ProtectTrails", actions = ["cloudtrail:StopLogging"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-plain"]).Statement : s.Sid] == ["ProtectTrails"]
    error_message = "A policy with no guardrails should hold its own statements only."
  }
}

run "ignores_the_guardrails_of_the_other_type" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { require_tls = false, require_tls_services = ["s3"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = { deny_root_user = false, allowed_regions = ["eu-west-2", "eu-west-1"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = length(jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement) == 3 && [for s in jsondecode(output.contents["rcp-ldo-tst-guardrails"]).Statement : s.Sid] == ["DenyInsecureTransport"]
    error_message = "A policy should use the guardrails of its own type only, and the check should not warn about the others."
  }
}

run "require_tls_can_be_turned_off_with_statements" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = { require_tls = false }
        statements = [{ sid = "ProtectSecrets", actions = ["secretsmanager:DeleteSecret"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [check.guardrails_are_on]

  assert {
    condition     = [for s in jsondecode(output.contents["rcp-ldo-tst-guardrails"]).Statement : s.Sid] == ["ProtectSecrets"]
    error_message = "require_tls = false should leave the policy's own statements."
  }
}

run "builds_a_service_control_policy_from_statements" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        targets = { workloads = "ou-ab12-cdef3456" }

        statements = [
          {
            sid       = "DenyRootUser"
            actions   = ["*"]
            resources = ["*"]
            conditions = [
              { test = "ArnLike", variable = "aws:PrincipalArn", values = ["arn:aws:iam::*:root"] },
              { test = "StringNotEquals", variable = "aws:RequestedRegion", values = ["eu-west-2"] },
              { test = "StringNotEquals", variable = "aws:RequestedRegion", values = ["eu-west-1"] },
              { test = "StringNotEquals", variable = "aws:PrincipalOrgID", values = ["o-exampleorgid"] },
            ]
          },
          {
            sid         = "AllowAllButSupport"
            effect      = "Allow"
            not_actions = ["support:*"]
          },
          {
            actions   = ["s3:DeleteBucket"]
            resources = ["arn:aws:s3:::ldo-logs", "arn:aws:s3:::ldo-audit"]
          },
        ]
      }
    }
  }

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : try(s.Sid, "none")] == ["DenyRootUser", "AllowAllButSupport", "none"]
    error_message = "The statements should be in the order given, with a Sid only where one is given."
  }

  assert {
    condition     = [for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : s.Effect] == ["Deny", "Allow", "Deny"]
    error_message = "effect should be written as given, and default to Deny."
  }

  assert {
    condition     = alltrue([for s in jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement : !contains(keys(s), "Principal")])
    error_message = "A service control policy statement should have no Principal."
  }

  assert {
    condition     = jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[1].NotAction == ["support:*"] && !contains(keys(jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[1]), "Action")
    error_message = "not_actions should be written as NotAction, with no Action beside it."
  }

  assert {
    condition     = jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[2].Resource == ["arn:aws:s3:::ldo-logs", "arn:aws:s3:::ldo-audit"] && !contains(keys(jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[2]), "Condition")
    error_message = "resources should be written as given, with no Condition when there are none."
  }

  assert {
    condition     = jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[0].Condition.ArnLike["aws:PrincipalArn"] == ["arn:aws:iam::*:root"]
    error_message = "A condition should be written under its test and its variable."
  }

  assert {
    condition     = jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[0].Condition.StringNotEquals["aws:RequestedRegion"] == ["eu-west-2", "eu-west-1"] && jsondecode(output.contents["scp-ldo-tst-guardrails"]).Statement[0].Condition.StringNotEquals["aws:PrincipalOrgID"] == ["o-exampleorgid"]
    error_message = "Conditions should be grouped by test, then by variable, with the values joined."
  }
}

run "gives_a_resource_control_policy_its_principal" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-tls" = {
        type    = "RESOURCE_CONTROL_POLICY"
        targets = { workloads = "ou-ab12-cdef3456" }

        statements = [
          { actions = ["s3:*"], conditions = [{ test = "BoolIfExists", variable = "aws:SecureTransport", values = ["false"] }] },
          { actions = ["sqs:*", "sts:AssumeRole"] },
        ]
      }
    }
  }

  assert {
    condition     = aws_organizations_policy.this["rcp-ldo-tst-tls"].type == "RESOURCE_CONTROL_POLICY"
    error_message = "type should pass through."
  }

  assert {
    condition     = alltrue([for s in jsondecode(output.contents["rcp-ldo-tst-tls"]).Statement : s.Principal == "*" && s.Effect == "Deny"])
    error_message = "Every resource control policy statement should deny, with everyone as the Principal."
  }

  assert {
    condition     = jsondecode(output.contents["rcp-ldo-tst-tls"]).Statement[0].Condition.BoolIfExists["aws:SecureTransport"] == ["false"]
    error_message = "A resource control policy statement should take conditions."
  }
}

run "takes_a_whole_policy" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-whole" = {
        content = "{ \"Version\": \"2012-10-17\", \"Statement\": { \"Effect\": \"Deny\", \"Action\": \"ec2:*\", \"Resource\": \"*\" } }"
        targets = { workloads = "ou-ab12-cdef3456" }
      }
      "tag-ldo-tst-cost" = {
        type    = "TAG_POLICY"
        content = "{\"tags\":{\"CostCentre\":{\"tag_key\":{\"@@assign\":\"CostCentre\"}}}}"
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = output.contents["scp-ldo-tst-whole"] == "{ \"Version\": \"2012-10-17\", \"Statement\": { \"Effect\": \"Deny\", \"Action\": \"ec2:*\", \"Resource\": \"*\" } }"
    error_message = "content should be written as given."
  }

  assert {
    condition     = aws_organizations_policy.this["tag-ldo-tst-cost"].type == "TAG_POLICY" && jsondecode(output.contents["tag-ldo-tst-cost"]).tags.CostCentre.tag_key["@@assign"] == "CostCentre"
    error_message = "content should take a policy of any type."
  }
}

run "attaches_to_a_root_an_ou_and_an_account" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-one" = {
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets = {
          everything = "r-ab12"
          workloads  = "ou-ab12-cdef3456"
          sandbox    = "111122223333"
        }
      }
      "scp-ldo-tst-two" = {
        statements = [{ actions = ["account:CloseAccount"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition = { for key, a in aws_organizations_policy_attachment.this : key => a.target_id } == {
      "scp-ldo-tst-one/everything" = "r-ab12"
      "scp-ldo-tst-one/workloads"  = "ou-ab12-cdef3456"
      "scp-ldo-tst-one/sandbox"    = "111122223333"
      "scp-ldo-tst-two/workloads"  = "ou-ab12-cdef3456"
    }
    error_message = "There should be one attachment for each policy and target, under <policy name>/<target label>."
  }
}

# The mocked provider makes the ids up, so this runs an apply to have them.
run "outputs" {
  command = apply

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = output.ids["scp-ldo-tst-deny-leave"] == aws_organizations_policy.this["scp-ldo-tst-deny-leave"].id && output.arns["scp-ldo-tst-deny-leave"] == aws_organizations_policy.this["scp-ldo-tst-deny-leave"].arn
    error_message = "ids and arns should be keyed by policy name."
  }

  assert {
    condition     = output.attachments["scp-ldo-tst-deny-leave/workloads"].policy_id == output.ids["scp-ldo-tst-deny-leave"] && output.attachments["scp-ldo-tst-deny-leave/workloads"].target_id == "ou-ab12-cdef3456"
    error_message = "attachments should hold the policy_id and the target_id."
  }

  assert {
    condition     = output.policies["scp-ldo-tst-deny-leave"].name == "scp-ldo-tst-deny-leave"
    error_message = "policies should hold the full resources."
  }
}

run "warns_without_policies" {
  command = plan

  variables {
    policies = {}
  }

  expect_failures = [check.has_policies]
}

run "warns_when_a_policy_has_no_target" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = { statements = [{ actions = ["organizations:LeaveOrganization"] }] }
    }
  }

  expect_failures = [check.policies_have_a_target]
}

run "refuses_a_name_that_is_too_long" {
  command = plan

  variables {
    policies = {
      (join("", [for i in range(129) : "a"])) = {
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_an_empty_name" {
  command = plan

  variables {
    policies = {
      "" = {
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_description_that_is_too_long" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        description = join("", [for i in range(513) : "a"])
        statements  = [{ actions = ["organizations:LeaveOrganization"] }]
        targets     = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_content_and_statements_together" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        content    = "{}"
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_policy_with_nothing_in_it" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = { targets = { workloads = "ou-ab12-cdef3456" } }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_content_and_guardrails_together" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        content    = "{}"
        guardrails = {}
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_resource_control_policy_with_tls_off_and_nothing_else" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = { require_tls = false }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_service_control_policy_with_every_guardrail_off" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = {
          deny_leaving_organization      = false
          deny_root_user                 = false
          deny_iam_users_and_access_keys = false
        }
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_guardrails_on_another_type" {
  command = plan

  variables {
    policies = {
      "tag-ldo-tst-cost" = {
        type       = "TAG_POLICY"
        guardrails = {}
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_region_that_is_a_city" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { allowed_regions = ["London"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_an_availability_zone" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { allowed_regions = ["eu-west-2a"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_no_exempt_actions" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { allowed_regions = ["eu-west-2", "eu-west-1"], region_exempt_actions = [] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_an_exempt_action_without_a_service" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-guardrails" = {
        guardrails = { allowed_regions = ["eu-west-2", "eu-west-1"], region_exempt_actions = ["*"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_no_tls_services" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = { require_tls_services = [] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_tls_service_written_as_an_action" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-guardrails" = {
        type       = "RESOURCE_CONTROL_POLICY"
        guardrails = { require_tls_services = ["s3:*"] }
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_content_that_is_not_json" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        content = "deny everything"
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_statements_on_another_type" {
  command = plan

  variables {
    policies = {
      "tag-ldo-tst-cost" = {
        type       = "TAG_POLICY"
        statements = [{ actions = ["ec2:*"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_actions_and_not_actions_together" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements = [{ actions = ["ec2:*"], not_actions = ["iam:*"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_statement_with_no_actions" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-none"  = { statements = [{ sid = "Nothing" }], targets = { workloads = "ou-ab12-cdef3456" } }
      "scp-ldo-tst-empty" = { statements = [{ actions = [] }], targets = { workloads = "ou-ab12-cdef3456" } }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_an_effect_iam_does_not_have" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements = [{ effect = "deny", actions = ["organizations:LeaveOrganization"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_allow_in_a_resource_control_policy" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-tls" = {
        type       = "RESOURCE_CONTROL_POLICY"
        statements = [{ effect = "Allow", actions = ["s3:*"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_not_actions_in_a_resource_control_policy" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-tls" = {
        type       = "RESOURCE_CONTROL_POLICY"
        statements = [{ not_actions = ["s3:*"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_every_action_in_a_resource_control_policy" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-tls" = {
        type       = "RESOURCE_CONTROL_POLICY"
        statements = [{ actions = ["*"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_allow_on_named_resources" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-allow" = {
        statements = [{ effect = "Allow", actions = ["s3:*"], resources = ["arn:aws:s3:::ldo-logs"] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_statement_with_no_resources" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements = [{ actions = ["organizations:LeaveOrganization"], resources = [] }]
        targets    = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_a_target_that_is_an_arn" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets    = { workloads = "arn:aws:organizations::111122223333:ou/o-exampleorgid/ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [var.policies]
}

run "refuses_an_account_id_that_is_too_short" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-deny-leave" = {
        statements = [{ actions = ["organizations:LeaveOrganization"] }]
        targets    = { sandbox = "11112222333" }
      }
    }
  }

  expect_failures = [var.policies]
}

# 10,240 characters is the most a service control policy takes: 8 for {"a":""}, and the rest zeros.
run "takes_a_service_control_policy_at_the_limit" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-long" = {
        content = jsonencode({ a = format("%010232d", 0) })
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = length(output.contents["scp-ldo-tst-long"]) == 10240
    error_message = "A service control policy of 10,240 characters should be taken."
  }
}

run "refuses_a_service_control_policy_over_the_limit" {
  command = plan

  variables {
    policies = {
      "scp-ldo-tst-long" = {
        content = jsonencode({ a = format("%010233d", 0) })
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [aws_organizations_policy.this]
}

run "refuses_a_resource_control_policy_over_the_limit" {
  command = plan

  variables {
    policies = {
      "rcp-ldo-tst-long" = {
        type    = "RESOURCE_CONTROL_POLICY"
        content = jsonencode({ a = format("%05113d", 0) })
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  expect_failures = [aws_organizations_policy.this]
}

# The limits of the other types are left to AWS.
run "takes_another_type_of_any_length" {
  command = plan

  variables {
    policies = {
      "tag-ldo-tst-long" = {
        type    = "TAG_POLICY"
        content = jsonencode({ a = format("%010233d", 0) })
        targets = { workloads = "ou-ab12-cdef3456" }
      }
    }
  }

  assert {
    condition     = length(output.contents["tag-ldo-tst-long"]) == 10241
    error_message = "The module should check the length of service control policies and resource control policies only."
  }
}
