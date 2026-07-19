###############################################################################
# Primary outputs (id + arn)
###############################################################################

output "id" {
 description = "The ID of the pipeline (the same string as name)."
 value = aws_codepipeline.this.id
}

output "arn" {
 description = <<EOT
The ARN of the pipeline (cross-resource reference type:
arn:aws:codepipeline:<region>:<account>:<name>). Used as the `resource`
argument this module wires into every aws_codestarnotifications_notification_rule,
and as the IAM policy Resource element for codepipeline:* actions scoped to
this pipeline.
EOT
 value = aws_codepipeline.this.arn
}

output "name" {
 description = "The name of the pipeline. Consumed by aws_codepipeline_webhook.target_pipeline (wired internally) and by third-party webhook registration in a sibling module (e.g. a github_repository_webhook pointed at webhook_urls)."
 value = aws_codepipeline.this.name
}

###############################################################################
# Pipeline attributes
###############################################################################

output "trigger_all" {
 description = <<EOT
The full list of triggers actually in effect on the pipeline, including any
default trigger AWS injects for a V2 pipeline that declares no explicit
trigger block. Empty for V1 pipelines. Useful for confirming what "trigger on
every commit" resolved to without a round-trip to the console.
EOT
 value = try(aws_codepipeline.this.trigger_all, [])
}

###############################################################################
# Webhooks
###############################################################################

output "webhook_arns" {
 description = "Map of webhook key => webhook ARN. Note: aws_codepipeline_webhook's id AND arn are both this same ARN string — there is no separate short id."
 value = { for k, w in aws_codepipeline_webhook.this: k => w.arn }
}

output "webhook_urls" {
 description = "Map of webhook key => POST-target URL. Register this URL with the third-party provider (e.g. a github_repository_webhook in a sibling GitHub-provider module) to trigger the pipeline."
 value = { for k, w in aws_codepipeline_webhook.this: k => w.url }
}

###############################################################################
# CodeStar Notifications rules
###############################################################################

output "notification_rule_arns" {
 description = "Map of notification-rule key => rule ARN. Note: aws_codestarnotifications_notification_rule's id AND arn are both this same ARN string, matching the webhook resource's pattern."
 value = { for k, n in aws_codestarnotifications_notification_rule.this: k => n.arn }
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the pipeline, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_codepipeline.this.tags_all
}
