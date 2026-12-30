variable "policies" {
  description = <<-EOT
    AWS Organizations policies to create, keyed by policy name (1 to 128 characters), each with the
    roots, OUs and accounts it is attached to.

    type is SERVICE_CONTROL_POLICY when unset. It also takes RESOURCE_CONTROL_POLICY, TAG_POLICY,
    BACKUP_POLICY and the other types the provider knows. The type must be enabled on the
    organisation first. Changing it replaces the policy.

    Give the policy itself with guardrails, statements or both, or with content on its own:
    - guardrails: statements the module writes, for a service control policy or a resource control
      policy. guardrails = {} turns on the baseline of the policy's type, and each one can be set to
      false. The fields of the other type are ignored.
    - statements: your own, for the same two types, written after the guardrails. Each statement
      takes actions or not_actions, with optional sid, effect (Deny), resources (["*"], which is
      everything) and conditions. Conditions with the same test and variable are joined. The module
      adds the Principal that a resource control policy must have.
    - content: the whole policy as a JSON string, for any type. It is written as given, white space
      included, which counts against the size limit: use jsonencode.

    The guardrails of a service control policy:
    - deny_leaving_organization (true): no account leaves the organisation.
    - deny_root_user (true): the root user of a member account can do nothing with its own
      credentials. Root sessions from the management account (central root access) still work.
    - deny_iam_users_and_access_keys (true): no new IAM users and no new access keys.
    - allowed_regions ([], which is off): requests to any other Region are denied, except for
      region_exempt_actions. Unset, those are the global services in the README; a value replaces
      that list.

    The guardrails of a resource control policy:
    - require_tls (true): requests sent without TLS are denied, for require_tls_services. Unset,
      those are the services in the README; a value replaces that list. Give service prefixes, such
      as s3.

    Allow in a service control policy grants nothing. It says what the accounts below may be allowed
    to do, and takes resources = ["*"] only. A resource control policy statement always denies, and
    names a service in each action (s3:*): it takes neither not_actions nor the action * on its own.

    A service control policy is at most 10,240 characters and a resource control policy 5,120.

    targets says what the policy is attached to, as a map of label to id: a root (r-...), an OU
    (ou-...) or a 12 digit account id. The label is yours to choose. It names the attachment in the
    state and in the attachments output, so changing it attaches the policy again. A policy with no
    targets changes nothing.

    skip_destroy leaves the policy in AWS when Terraform destroys it, and attachment_skip_destroy
    leaves it attached. Set both to keep a policy in force: AWS does not delete a policy that is
    attached.

    tags are added to the module's tags. description takes up to 512 characters.
  EOT
  type = map(object({
    type        = optional(string, "SERVICE_CONTROL_POLICY")
    description = optional(string)
    content     = optional(string)

    guardrails = optional(object({
      deny_leaving_organization      = optional(bool, true)
      deny_root_user                 = optional(bool, true)
      deny_iam_users_and_access_keys = optional(bool, true)
      allowed_regions                = optional(list(string), [])
      region_exempt_actions          = optional(list(string))

      require_tls          = optional(bool, true)
      require_tls_services = optional(list(string))
    }))

    statements = optional(list(object({
      sid         = optional(string)
      effect      = optional(string, "Deny")
      actions     = optional(list(string))
      not_actions = optional(list(string))
      resources   = optional(list(string), ["*"])
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), [])

    targets = optional(map(string), {})

    skip_destroy            = optional(bool)
    attachment_skip_destroy = optional(bool)

    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.policies) : length(name) >= 1 && length(name) <= 128])
    error_message = "Each policy name must be 1 to 128 characters."
  }

  validation {
    condition     = alltrue([for p in values(var.policies) : p.description == null ? true : length(p.description) <= 512])
    error_message = "A policy's description takes at most 512 characters."
  }

  validation {
    condition     = alltrue([for p in values(var.policies) : p.content == null || (p.guardrails == null && length(p.statements) == 0)])
    error_message = "content is the whole policy, so a policy with content takes neither guardrails nor statements."
  }

  validation {
    condition = alltrue([
      for p in values(var.policies) : p.content != null || length(p.statements) > 0 || (
        p.guardrails == null ? false :
        p.type == "RESOURCE_CONTROL_POLICY" ? p.guardrails.require_tls :
        p.type == "SERVICE_CONTROL_POLICY" ? anytrue([
          p.guardrails.deny_leaving_organization, p.guardrails.deny_root_user,
          p.guardrails.deny_iam_users_and_access_keys, length(p.guardrails.allowed_regions) > 0
        ]) : true
      )
    ])
    error_message = "A policy has nothing in it. Give it content, statements, or guardrails with at least one guardrail of its type on: require_tls is the only one of a RESOURCE_CONTROL_POLICY."
  }

  validation {
    condition     = alltrue([for p in values(var.policies) : p.guardrails == null || contains(["SERVICE_CONTROL_POLICY", "RESOURCE_CONTROL_POLICY"], p.type)])
    error_message = "guardrails is for SERVICE_CONTROL_POLICY and RESOURCE_CONTROL_POLICY only. Give a policy of another type in content."
  }

  validation {
    condition     = alltrue(flatten([for p in values(var.policies) : [for region in try(p.guardrails.allowed_regions, []) : can(regex("^[a-z]+(-[a-z]+)+-[0-9]+$", region))]]))
    error_message = "Each of allowed_regions must be the name of a Region, such as eu-west-2, not a city or an Availability Zone."
  }

  validation {
    condition = alltrue([
      for actions in [for p in values(var.policies) : try(p.guardrails.region_exempt_actions, null)] :
      actions == null ? true : length(actions) > 0 && alltrue([for a in actions : can(regex("^[a-z0-9-]+:.+$", a))])
    ])
    error_message = "region_exempt_actions needs at least one action, each with its service, such as iam:*. Leave it unset for the module's own list."
  }

  validation {
    condition = alltrue([
      for services in [for p in values(var.policies) : try(p.guardrails.require_tls_services, null)] :
      services == null ? true : length(services) > 0 && alltrue([for s in services : can(regex("^[a-z0-9-]+$", s))])
    ])
    error_message = "require_tls_services needs at least one service prefix, such as s3 (not s3:*). Leave it unset for the module's own list, or set require_tls = false to turn the guardrail off."
  }

  validation {
    condition     = alltrue([for p in values(var.policies) : p.content == null ? true : can(jsondecode(p.content))])
    error_message = "content must be a JSON string (use jsonencode)."
  }

  validation {
    condition     = alltrue([for p in values(var.policies) : length(p.statements) == 0 || contains(["SERVICE_CONTROL_POLICY", "RESOURCE_CONTROL_POLICY"], p.type)])
    error_message = "statements is for SERVICE_CONTROL_POLICY and RESOURCE_CONTROL_POLICY only. The other types have a language of their own: give the whole policy in content."
  }

  validation {
    condition = alltrue(flatten([
      for p in values(var.policies) : [for s in p.statements : (s.actions == null) != (s.not_actions == null) && length(s.actions == null ? coalesce(s.not_actions, []) : s.actions) > 0]
    ]))
    error_message = "Each statement needs exactly one of actions and not_actions, with at least one action in it."
  }

  validation {
    condition     = alltrue(flatten([for p in values(var.policies) : [for s in p.statements : contains(["Allow", "Deny"], s.effect)]]))
    error_message = "A statement's effect must be Allow or Deny."
  }

  validation {
    condition     = alltrue(flatten([for p in values(var.policies) : [for s in p.statements : s.effect != "Allow" if p.type == "RESOURCE_CONTROL_POLICY"]]))
    error_message = "A RESOURCE_CONTROL_POLICY statement's effect must be Deny. AWS takes Allow in its own RCPFullAWSAccess policy only."
  }

  # AWS checks the next two only when the policy is written, so they are checked here at plan.
  validation {
    condition     = alltrue(flatten([for p in values(var.policies) : [for s in p.statements : s.not_actions == null && !contains(coalesce(s.actions, []), "*") if p.type == "RESOURCE_CONTROL_POLICY"]]))
    error_message = "A RESOURCE_CONTROL_POLICY statement takes actions, not not_actions, and each action must name a service, such as s3:*. AWS refuses the action * on its own."
  }

  validation {
    condition     = alltrue(flatten([for p in values(var.policies) : [for s in p.statements : length(s.resources) > 0 && (s.effect != "Allow" || alltrue([for r in s.resources : r == "*"]))]]))
    error_message = "Each statement needs at least one resource, and a statement with effect Allow takes resources = [\"*\"] only."
  }

  validation {
    condition = alltrue(flatten([
      for p in values(var.policies) : [
        for id in values(p.targets) : can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[0-9a-z]{8,32}|[0-9]{12})$", id))
      ]
    ]))
    error_message = "Each target must be the id of a root (r-...), of an OU (ou-...-...) or of an account (12 digits), not a name or an ARN."
  }
}

variable "tags" {
  description = "Tags to apply to the policies."
  type        = map(string)
  default     = {}
  nullable    = false
}
