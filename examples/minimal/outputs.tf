output "contents" {
  description = "Map of policy name to the policy the module wrote."
  value       = module.policy.contents
}

output "ids" {
  description = "Map of policy name to id."
  value       = module.policy.ids
}

output "root_id" {
  description = "Id of the organisation's root, which targets takes to attach a policy to the whole organisation."
  value       = data.aws_organizations_organization.current.roots[0].id
}
