output "attachments" {
  description = "Map of policy name and target label, joined by a slash, to the policy_id and target_id of that attachment."
  value       = module.policy.attachments
}

output "contents" {
  description = "Map of policy name to the policy the module wrote."
  value       = module.policy.contents
}

output "ids" {
  description = "Map of policy name to id."
  value       = module.policy.ids
}
