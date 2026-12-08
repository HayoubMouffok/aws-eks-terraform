output "state_bucket" {
  description = "À copier dans la variable GitHub TF_STATE_BUCKET"
  value       = aws_s3_bucket.state.bucket
}

output "plan_role_arn" {
  description = "À copier dans la variable GitHub AWS_PLAN_ROLE_ARN"
  value       = aws_iam_role.plan.arn
}

output "apply_role_arn" {
  description = "À copier dans la variable GitHub AWS_APPLY_ROLE_ARN"
  value       = aws_iam_role.apply.arn
}

output "boundary_charges_arn" {
  description = "Permissions boundary appliquée par infra/ à tous les rôles qu'il crée"
  value       = aws_iam_policy.limites_charges.arn
}
