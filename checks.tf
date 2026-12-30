# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one policy.
check "has_policies" {
  assert {
    condition     = length(var.policies) > 0
    error_message = "No policies were supplied, so this module creates nothing."
  }
}

# AWS takes a policy with no target and says nothing, so a forgotten one looks like a guardrail.
check "policies_have_a_target" {
  assert {
    condition     = alltrue([for p in values(var.policies) : length(p.targets) > 0])
    error_message = "A policy has no targets, so it is attached to nothing and changes nothing."
  }
}
