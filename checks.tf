# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one policy.
check "has_policies" {
  assert {
    condition     = length(var.policies) > 0
    error_message = "No policies were supplied, so this module creates nothing."
  }
}

# The baseline guardrails are on unless they are turned off, and one that is off protects nothing.
check "guardrails_are_on" {
  assert {
    condition = alltrue([
      for p in values(var.policies) : p.guardrails == null ? true : (
        p.type == "RESOURCE_CONTROL_POLICY" ? p.guardrails.require_tls :
        p.guardrails.deny_leaving_organization && p.guardrails.deny_root_user && p.guardrails.deny_iam_users_and_access_keys
      )
    ])
    error_message = "A policy's guardrails have deny_leaving_organization, deny_root_user, deny_iam_users_and_access_keys or require_tls set to false, so the policy does not cover that. Fine when another policy on the same targets does."
  }
}

# AWS takes a policy with no target and says nothing, so a forgotten one looks like a guardrail.
check "policies_have_a_target" {
  assert {
    condition     = alltrue([for p in values(var.policies) : length(p.targets) > 0])
    error_message = "A policy has no targets, so it is attached to nothing and changes nothing."
  }
}
