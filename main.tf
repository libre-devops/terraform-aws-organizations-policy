# Organizations policies keyed by name, with their attachments. A policy of any type is a whole JSON
# document in content. A service control policy or a resource control policy can be built from
# statements instead, which deny unless they say otherwise. A policy does nothing until it has a
# target. Organizations is a global service, so nothing here takes a region.

locals {
  # The two types that are written in the IAM policy language, which is what the builder writes, and
  # the most characters AWS takes for each.
  max_characters = {
    SERVICE_CONTROL_POLICY  = 10240
    RESOURCE_CONTROL_POLICY = 5120
  }

  # jsonencode writes no white space, and white space counts against the size limit.
  contents = {
    for name, p in var.policies : name => p.content != null ? p.content : jsonencode({
      Version = "2012-10-17"
      Statement = [
        for statement in p.statements : merge(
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
