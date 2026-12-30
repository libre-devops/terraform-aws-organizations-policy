output "arns" {
  description = "Map of policy name to ARN. The ARN holds the account id of the organisation's management account."
  value       = { for name, p in aws_organizations_policy.this : name => p.arn }
}

output "attachments" {
  description = "Map of policy name and target label, joined by a slash, to the policy_id and target_id of that attachment."
  value       = { for key, a in aws_organizations_policy_attachment.this : key => { policy_id = a.policy_id, target_id = a.target_id } }
}

output "contents" {
  description = "Map of policy name to the policy the module wrote, as JSON."
  value       = { for name, p in aws_organizations_policy.this : name => p.content }
}

output "ids" {
  description = "Map of policy name to id (p-...)."
  value       = { for name, p in aws_organizations_policy.this : name => p.id }
}

output "policies" {
  description = "The full aws_organizations_policy resources, keyed by name."
  value       = aws_organizations_policy.this
}

output "tags" {
  description = "Map of policy name to the tags on the policy."
  value       = { for name, p in aws_organizations_policy.this : name => p.tags }
}
