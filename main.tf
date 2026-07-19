###############################################################################
# CodePipeline (keystone)
#
# stages/actions are rendered from an ORDERED list (var.stages), not a
# for_each-keyed map — list order is the pipeline graph order. Every other
# repeating structure in this module (webhooks, notification_rules,
# cross_region_artifact_stores, triggers, pipeline_variables) has no inherent
# order, so those use for_each/dynamic over a map keyed by a stable string.
###############################################################################

resource "aws_codepipeline" "this" {
 name = var.name
 role_arn = var.role_arn
 pipeline_type = var.pipeline_type
 execution_mode = var.execution_mode

 # Primary artifact store — always encrypted with the caller-supplied CMK;
 # there is no "no encryption" variant for this block (secure-by-default,
 # non-negotiable per SCOPE.md). Never sets `region` — that would make this a
 # cross-region store, which is what cross_region_artifact_stores is for.
 artifact_store {
 location = var.artifact_store_bucket_name
 type = var.artifact_store_type

 encryption_key {
 id = var.kms_key_arn
 type = var.artifact_store_encryption_key_type
 }
 }

 dynamic "artifact_store" {
 for_each = var.cross_region_artifact_stores
 content {
 location = artifact_store.value.bucket_name
 type = var.artifact_store_type
 region = artifact_store.key

 encryption_key {
 id = artifact_store.value.kms_key_arn
 type = var.artifact_store_encryption_key_type
 }
 }
 }

 dynamic "stage" {
 for_each = var.stages
 content {
 name = stage.value.name

 dynamic "action" {
 for_each = stage.value.action
 content {
 name = action.value.name
 category = action.value.category
 owner = action.value.owner
 provider = action.value.provider
 version = action.value.version
 configuration = action.value.configuration
 input_artifacts = action.value.input_artifacts
 output_artifacts = action.value.output_artifacts
 role_arn = try(action.value.role_arn, null)
 run_order = try(action.value.run_order, null)
 region = try(action.value.region, null)
 namespace = try(action.value.namespace, null)
 }
 }

 dynamic "before_entry" {
 for_each = stage.value.before_entry != null ? [stage.value.before_entry]: []
 content {
 condition {
 result = try(before_entry.value.condition.result, null)

 dynamic "rule" {
 for_each = try(before_entry.value.condition.rule, [])
 content {
 name = rule.value.name
 commands = try(rule.value.commands, null)
 configuration = rule.value.configuration
 input_artifacts = rule.value.input_artifacts
 region = try(rule.value.region, null)
 role_arn = try(rule.value.role_arn, null)
 timeout_in_minutes = try(rule.value.timeout_in_minutes, null)

 rule_type_id {
 category = rule.value.rule_type_id.category
 provider = rule.value.rule_type_id.provider
 owner = rule.value.rule_type_id.owner
 version = try(rule.value.rule_type_id.version, null)
 }
 }
 }
 }
 }
 }

 dynamic "on_success" {
 for_each = stage.value.on_success != null ? [stage.value.on_success]: []
 content {
 condition {
 result = try(on_success.value.condition.result, null)

 dynamic "rule" {
 for_each = try(on_success.value.condition.rule, [])
 content {
 name = rule.value.name
 commands = try(rule.value.commands, null)
 configuration = rule.value.configuration
 input_artifacts = rule.value.input_artifacts
 region = try(rule.value.region, null)
 role_arn = try(rule.value.role_arn, null)
 timeout_in_minutes = try(rule.value.timeout_in_minutes, null)

 rule_type_id {
 category = rule.value.rule_type_id.category
 provider = rule.value.rule_type_id.provider
 owner = rule.value.rule_type_id.owner
 version = try(rule.value.rule_type_id.version, null)
 }
 }
 }
 }
 }
 }

 dynamic "on_failure" {
 for_each = stage.value.on_failure != null ? [stage.value.on_failure]: []
 content {
 result = try(on_failure.value.result, null)

 dynamic "condition" {
 for_each = on_failure.value.condition != null ? [on_failure.value.condition]: []
 content {
 result = try(condition.value.result, null)

 dynamic "rule" {
 for_each = try(condition.value.rule, [])
 content {
 name = rule.value.name
 commands = try(rule.value.commands, null)
 configuration = rule.value.configuration
 input_artifacts = rule.value.input_artifacts
 region = try(rule.value.region, null)
 role_arn = try(rule.value.role_arn, null)
 timeout_in_minutes = try(rule.value.timeout_in_minutes, null)

 rule_type_id {
 category = rule.value.rule_type_id.category
 provider = rule.value.rule_type_id.provider
 owner = rule.value.rule_type_id.owner
 version = try(rule.value.rule_type_id.version, null)
 }
 }
 }
 }
 }

 dynamic "retry_configuration" {
 for_each = try(on_failure.value.retry_configuration, null) != null ? [on_failure.value.retry_configuration]: []
 content {
 retry_mode = try(retry_configuration.value.retry_mode, null)
 }
 }
 }
 }
 }
 }

 # trigger / variable blocks are V2-only — enforced by var.triggers' and
 # var.pipeline_variables' own validation blocks, so both maps are
 # guaranteed empty here whenever pipeline_type is "V1".
 dynamic "trigger" {
 for_each = var.triggers
 content {
 provider_type = trigger.value.provider_type

 git_configuration {
 source_action_name = trigger.key

 dynamic "pull_request" {
 for_each = trigger.value.pull_request != null ? [trigger.value.pull_request]: []
 content {
 events = pull_request.value.events

 dynamic "branches" {
 for_each = pull_request.value.branches != null ? [pull_request.value.branches]: []
 content {
 includes = branches.value.includes
 excludes = branches.value.excludes
 }
 }

 dynamic "file_paths" {
 for_each = pull_request.value.file_paths != null ? [pull_request.value.file_paths]: []
 content {
 includes = file_paths.value.includes
 excludes = file_paths.value.excludes
 }
 }
 }
 }

 dynamic "push" {
 for_each = trigger.value.push != null ? [trigger.value.push]: []
 content {
 dynamic "branches" {
 for_each = push.value.branches != null ? [push.value.branches]: []
 content {
 includes = branches.value.includes
 excludes = branches.value.excludes
 }
 }

 dynamic "file_paths" {
 for_each = push.value.file_paths != null ? [push.value.file_paths]: []
 content {
 includes = file_paths.value.includes
 excludes = file_paths.value.excludes
 }
 }

 dynamic "tags" {
 for_each = push.value.tags != null ? [push.value.tags]: []
 content {
 includes = tags.value.includes
 excludes = tags.value.excludes
 }
 }
 }
 }
 }
 }
 }

 dynamic "variable" {
 for_each = var.pipeline_variables
 content {
 name = variable.key
 default_value = try(variable.value.default_value, null)
 description = try(variable.value.description, null)
 }
 }

 tags = var.tags
}

###############################################################################
# Legacy third-party webhooks (child collection — for_each over map)
###############################################################################

resource "aws_codepipeline_webhook" "this" {
 for_each = var.webhooks

 name = each.key
 authentication = each.value.authentication
 target_action = each.value.target_action
 target_pipeline = aws_codepipeline.this.name

 # Required for IP and GITHUB_HMAC; omitted entirely for UNAUTHENTICATED.
 dynamic "authentication_configuration" {
 for_each = each.value.authentication != "UNAUTHENTICATED" ? [each.value]: []
 content {
 secret_token = try(var.webhook_secret_tokens[each.key], null)
 allowed_ip_range = try(authentication_configuration.value.allowed_ip_range, null)
 }
 }

 dynamic "filter" {
 for_each = each.value.filter
 content {
 json_path = filter.value.json_path
 match_equals = filter.value.match_equals
 }
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# CodeStar Notifications rules (child collection — for_each over map)
###############################################################################

resource "aws_codestarnotifications_notification_rule" "this" {
 for_each = var.notification_rules

 name = each.key
 detail_type = each.value.detail_type
 event_type_ids = each.value.event_type_ids
 resource = aws_codepipeline.this.arn
 status = each.value.status

 dynamic "target" {
 for_each = each.value.targets
 content {
 address = target.value.address
 type = target.value.type
 }
 }

 tags = merge(var.tags, each.value.tags)
}
