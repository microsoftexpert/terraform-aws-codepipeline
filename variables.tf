###############################################################################
# Identity
###############################################################################

variable "name" {
 description = <<EOT
Name of the pipeline. FORCE-NEW — AWS CodePipeline does not support renaming a
pipeline via UpdatePipeline; changing this destroys and recreates the pipeline
(and every child aws_codepipeline_webhook / aws_codestarnotifications_notification_rule
that targets it). Must be 1-100 characters from [A-Za-z0-9.@\-_]. The pipeline's
id is the same string.
EOT
 type = string

 validation {
 condition = length(var.name) > 0 && length(var.name) <= 100
 error_message = "name must be 1-100 characters."
 }

 validation {
 condition = can(regex("^[A-Za-z0-9.@_-]+$", var.name))
 error_message = "name may contain only letters, numbers, and the characters. @ _ -"
 }
}

###############################################################################
# Required arguments
###############################################################################

variable "role_arn" {
 description = <<EOT
ARN of the IAM service role CodePipeline assumes to make calls to other AWS
services on the pipeline's behalf. REQUIRED. Wire from terraform-aws-iam-role
(arn output); the role's trust policy must allow codepipeline.amazonaws.com to
sts:AssumeRole.

 iam:PassRole gotcha (caller identity): the principal running terraform apply
 must be allowed to pass THIS SPECIFIC role arn to codepipeline.amazonaws.com
 (scope the statement to this arn, never Resource = "*", and add an
 iam:PassedToService = codepipeline.amazonaws.com condition where supported) or
 CreatePipeline/UpdatePipeline fails with AccessDenied. See SCOPE.md
 "## Required IAM permissions".

 Transitive-permissions gotcha (the role's OWN policy, not the caller's): this
 module never creates or attaches policy to role_arn — that is
 terraform-aws-iam-role's / the caller's job. But because CodePipeline actions
 invoke other services AT PIPELINE-EXECUTION TIME using this role, the role's
 policy must independently grant everything every configured action needs:
 s3:GetObject/PutObject on the artifact bucket, kms:Decrypt/Encrypt/
 GenerateDataKey on kms_key_arn, codestar-connections:UseConnection for
 CodeStarSourceConnection sources, codebuild:StartBuild/BatchGetBuilds,
 codedeploy:CreateDeployment/Get*, ecs:UpdateService (+ its OWN nested
 iam:PassRole for the ECS task/execution role), cloudformation:* for deploy
 actions (+ its OWN nested iam:PassRole for whatever role CloudFormation
 assumes), lambda:InvokeFunction, and sns:Publish for manual-approval
 notifications. This module's blast radius stops at the pipeline resource
 itself; union the per-action-type statements from the CodePipeline action
 reference into the role's policy outside this module.
EOT
 type = string

 validation {
 condition = can(regex("^arn:aws[a-zA-Z-]*:iam::[0-9]{12}:role/", var.role_arn))
 error_message = "role_arn must be a valid IAM role ARN (arn:aws:iam::<account>:role/...)."
 }
}

variable "artifact_store_bucket_name" {
 description = <<EOT
Name (NOT the arn) of the S3 bucket CodePipeline uses as the primary artifact
store — the artifact_store.location argument takes a bucket NAME, unlike most
of this library's cross-module wiring which passes an arn. REQUIRED. Wire from
terraform-aws-s3-bucket's name output (not its arn output) — a common copy-paste
mistake. The bucket must already exist in the SAME Region as this pipeline;
for cross-region pipelines, add one entry per additional Region to
cross_region_artifact_stores instead of listing it here.
EOT
 type = string

 validation {
 condition = length(var.artifact_store_bucket_name) >= 3 && length(var.artifact_store_bucket_name) <= 63
 error_message = "artifact_store_bucket_name must be 3-63 characters (S3 bucket naming rules)."
 }

 validation {
 condition = can(regex("^[a-z0-9][a-z0-9.-]*[a-z0-9]$", var.artifact_store_bucket_name))
 error_message = "artifact_store_bucket_name must be a valid, lowercase S3 bucket name."
 }
}

variable "kms_key_arn" {
 description = <<EOT
ARN (or key id) of the customer-managed KMS key CodePipeline uses to encrypt
the primary artifact store. REQUIRED — this module always renders an
encryption_key block; there is no "no encryption" opt-out for the primary
artifact store per secure-by-default policy (see SCOPE.md). Wire from
terraform-aws-kms (arn output). MUST be a symmetric CMK — CodePipeline does not
support asymmetric KMS keys for artifact encryption; supplying one fails at
pipeline EXECUTION time (encrypt/decrypt), not at terraform apply time. The
CMK's own key policy must separately grant kms:Decrypt/kms:Encrypt/
kms:GenerateDataKey to role_arn (and to any cross-account principal for
cross-account pipelines) — this module does not manage that grant.
EOT
 type = string

 validation {
 condition = can(regex("^arn:aws[a-zA-Z-]*:kms:[a-z0-9-]+:[0-9]{12}:(key|alias)/", var.kms_key_arn))
 error_message = "kms_key_arn must be a valid KMS key or alias ARN (arn:aws:kms:<region>:<account>:key/... or:alias/...)."
 }
}

variable "stages" {
 description = <<EOT
Ordered list of pipeline stages, each rendered as one native `stage` block
with nested `action` blocks — NOT a for_each-keyed collection. List order IS
the pipeline graph order; reordering this list reorders stage execution.
REQUIRED — CreatePipeline rejects a pipeline with fewer than two stages, and
the first stage must contain only Source actions (enforced here via
validation since the provider does not catch it until apply).

 stages = [
 {
 name = "Source"
 action = [{
 name = "Source"
 category = "Source"
 owner = "AWS"
 provider = "CodeStarSourceConnection"
 version = "1"
 output_artifacts = ["source_output"]
 configuration = {
 ConnectionArn = "<codestar connection arn>"
 FullRepositoryId = "my-org/my-repo"
 BranchName = "main"
 DetectChanges = "true" # free-form config key; not validated by the provider
 }
 }]
 },
 {
 name = "Build"
 action = [{
 name = "Build"
 category = "Build"
 owner = "AWS"
 provider = "CodeBuild"
 version = "1"
 input_artifacts = ["source_output"]
 output_artifacts = ["build_output"]
 configuration = { ProjectName = "my-codebuild-project" }
 }]
 }
 ]

Per-stage fields:
 - name: (Required) Stage name, unique within the pipeline.
 - action: (Required) One or more actions, each:
 - name: (Required) Action name, unique within the stage.
 - category: (Required) One of: Approval, Build, Deploy, Invoke, Source, Test.
 - owner: (Required) One of: AWS, Custom, ThirdParty.
 - provider: (Required) Action provider (e.g. "CodeBuild", "CodeStarSourceConnection").
 - version: (Required) Action type version string (e.g. "1").
 - configuration: (Optional) Free-form map of provider-specific config. Default {}.
 - input_artifacts: (Optional) Artifact names consumed. Default [].
 - output_artifacts: (Optional) Artifact names produced; unique per pipeline. Default [].
 - role_arn: (Optional) Per-action IAM role, assumed via the pipeline's role_arn.
 - run_order: (Optional) Ordering within the stage for parallel/sequential actions.
 - region: (Optional) Region to run the action in (cross-region pipelines only).
 - namespace: (Optional) Namespace for the action's output variables.
 - before_entry: (Optional) Gate entry to the stage on a condition. See condition shape below.
 - on_success: (Optional) Gate stage success on a condition. See condition shape below.
 - on_failure: (Optional) Failure handling: condition, result (ROLLBACK|FAIL|RETRY|SKIP),
 and retry_configuration.retry_mode (FAILED_ACTIONS|ALL_ACTIONS).

 condition shape (before_entry.condition / on_success.condition / on_failure.condition):
 - result: (Optional) ROLLBACK | FAIL | RETRY | SKIP.
 - rule: (Optional) List of rule blocks:
 - name: (Required) Rule name (e.g. "VariableCheck").
 - rule_type_id: (Required) { category = "Rule" (only valid value), provider = string,
 owner = optional("AWS"), version = optional(string) }.
 - commands: (Optional) Shell commands for the "commands" rule provider.
 - configuration: (Optional) Free-form map. Default {}.
 - input_artifacts: (Optional) List. Default [].
 - region: (Optional) Region for the rule.
 - role_arn: (Optional) Role ARN for the rule.
 - timeout_in_minutes: (Optional) Rule action timeout.
EOT
 type = list(object({
 name = string
 action = list(object({
 name = string
 category = string
 owner = string
 provider = string
 version = string
 configuration = optional(map(string), {})
 input_artifacts = optional(list(string), [])
 output_artifacts = optional(list(string), [])
 role_arn = optional(string)
 run_order = optional(number)
 region = optional(string)
 namespace = optional(string)
 }))
 before_entry = optional(object({
 condition = object({
 result = optional(string)
 rule = optional(list(object({
 name = string
 rule_type_id = object({
 category = string
 provider = string
 owner = optional(string, "AWS")
 version = optional(string)
 })
 commands = optional(list(string))
 configuration = optional(map(string), {})
 input_artifacts = optional(list(string), [])
 region = optional(string)
 role_arn = optional(string)
 timeout_in_minutes = optional(number)
 })), [])
 })
 }))
 on_success = optional(object({
 condition = object({
 result = optional(string)
 rule = optional(list(object({
 name = string
 rule_type_id = object({
 category = string
 provider = string
 owner = optional(string, "AWS")
 version = optional(string)
 })
 commands = optional(list(string))
 configuration = optional(map(string), {})
 input_artifacts = optional(list(string), [])
 region = optional(string)
 role_arn = optional(string)
 timeout_in_minutes = optional(number)
 })), [])
 })
 }))
 on_failure = optional(object({
 condition = optional(object({
 result = optional(string)
 rule = optional(list(object({
 name = string
 rule_type_id = object({
 category = string
 provider = string
 owner = optional(string, "AWS")
 version = optional(string)
 })
 commands = optional(list(string))
 configuration = optional(map(string), {})
 input_artifacts = optional(list(string), [])
 region = optional(string)
 role_arn = optional(string)
 timeout_in_minutes = optional(number)
 })), [])
 }))
 result = optional(string)
 retry_configuration = optional(object({
 retry_mode = optional(string)
 }))
 }))
 }))

 validation {
 condition = length(var.stages) >= 2
 error_message = "stages must contain at least two stage blocks — AWS CodePipeline CreatePipeline rejects pipelines with fewer than two stages."
 }

 validation {
 condition = length(var.stages) < 1 ? true: alltrue([for a in var.stages[0].action: a.category == "Source"])
 error_message = "The first stage must contain only Source actions — AWS CodePipeline CreatePipeline rejects a first stage with any other action category."
 }

 validation {
 condition = alltrue(flatten([
 for s in var.stages: [
 for a in s.action: contains(["Approval", "Build", "Deploy", "Invoke", "Source", "Test"], a.category)
 ]
 ]))
 error_message = "Every action.category must be one of: Approval, Build, Deploy, Invoke, Source, Test."
 }

 validation {
 condition = alltrue(flatten([
 for s in var.stages: [
 for a in s.action: contains(["AWS", "Custom", "ThirdParty"], a.owner)
 ]
 ]))
 error_message = "Every action.owner must be one of: AWS, Custom, ThirdParty."
 }

 validation {
 condition = alltrue([
 for s in var.stages: ((try(s.before_entry.condition.result, null) == null || contains(["ROLLBACK", "FAIL", "RETRY", "SKIP"], s.before_entry.condition.result))
 && (try(s.on_success.condition.result, null) == null || contains(["ROLLBACK", "FAIL", "RETRY", "SKIP"], s.on_success.condition.result))
 && (try(s.on_failure.condition.result, null) == null || contains(["ROLLBACK", "FAIL", "RETRY", "SKIP"], s.on_failure.condition.result))
 && (try(s.on_failure.result, null) == null || contains(["ROLLBACK", "FAIL", "RETRY", "SKIP"], s.on_failure.result)))
 ])
 error_message = "before_entry/on_success/on_failure condition.result and on_failure.result must be one of: ROLLBACK, FAIL, RETRY, SKIP."
 }

 validation {
 condition = alltrue([
 for s in var.stages:
 try(s.on_failure.retry_configuration.retry_mode, null) == null || contains(["FAILED_ACTIONS", "ALL_ACTIONS"], s.on_failure.retry_configuration.retry_mode)
 ])
 error_message = "on_failure.retry_configuration.retry_mode must be one of: FAILED_ACTIONS, ALL_ACTIONS."
 }

 validation {
 condition = alltrue(flatten([
 for s in var.stages: concat([for r in try(s.before_entry.condition.rule, []): r.rule_type_id.category == "Rule"],
 [for r in try(s.on_success.condition.rule, []): r.rule_type_id.category == "Rule"],
 [for r in try(s.on_failure.condition.rule, []): r.rule_type_id.category == "Rule"])
 ]))
 error_message = "rule.rule_type_id.category only supports the value \"Rule\"."
 }
}

###############################################################################
# Optional pipeline configuration
###############################################################################

variable "pipeline_type" {
 description = <<EOT
Pipeline type. "V1" (default, matches the provider default) is the classic
pipeline. "V2" is required to use trigger blocks (Git-event filtering beyond
"any commit"), pipeline_variables, or a QUEUED/PARALLEL execution_mode. V2
also carries its own per-active-pipeline monthly charge in addition to
per-execution charges — see the CodePipeline pricing page before defaulting
every pipeline to V2.
EOT
 type = string
 default = "V1"

 validation {
 condition = contains(["V1", "V2"], var.pipeline_type)
 error_message = "pipeline_type must be one of: V1, V2."
 }
}

variable "execution_mode" {
 description = <<EOT
How the pipeline handles multiple concurrent executions. "SUPERSEDED"
(default, matches the provider default) — a running execution is superseded
by a newer one at the same stage. "QUEUED" / "PARALLEL" require
pipeline_type = "V2".
EOT
 type = string
 default = "SUPERSEDED"

 validation {
 condition = contains(["SUPERSEDED", "QUEUED", "PARALLEL"], var.execution_mode)
 error_message = "execution_mode must be one of: SUPERSEDED, QUEUED, PARALLEL."
 }

 validation {
 condition = var.execution_mode == "SUPERSEDED" || var.pipeline_type == "V2"
 error_message = "execution_mode = QUEUED or PARALLEL requires pipeline_type = \"V2\"."
 }
}

variable "artifact_store_type" {
 description = <<EOT
Type of the artifact store. Only "S3" is supported by AWS CodePipeline today;
the provider models this as a free string rather than an enum, so this module
closes the value set with a validation block per standards. Left as a
variable (rather than hardcoded) so a future AWS-added store type does not
require a module change, only a variable-value change.
EOT
 type = string
 default = "S3"

 validation {
 condition = var.artifact_store_type == "S3"
 error_message = "artifact_store_type only supports the value \"S3\" (the only value AWS CodePipeline currently accepts)."
 }
}

variable "artifact_store_encryption_key_type" {
 description = <<EOT
Type of the artifact store's encryption_key. Only "KMS" is supported by AWS
CodePipeline today; closed via validation for the same reason as
artifact_store_type. Applies to every artifact_store block this module
renders (the primary store and every cross_region_artifact_stores entry).
EOT
 type = string
 default = "KMS"

 validation {
 condition = var.artifact_store_encryption_key_type == "KMS"
 error_message = "artifact_store_encryption_key_type only supports the value \"KMS\" (the only value AWS CodePipeline currently accepts)."
 }
}

variable "cross_region_artifact_stores" {
 description = <<EOT
Map of additional regional artifact stores keyed by AWS Region code, each
rendered as one additional artifact_store block with region set. REQUIRED for
cross-region pipelines — one entry per Region any action.region targets other
than the pipeline's home Region — and left empty ({}) for single-region
pipelines. Do NOT add an entry for the pipeline's own Region: that is the
primary artifact_store_bucket_name / kms_key_arn pair above, which never sets
region. Each bucket must already exist in the named Region (wire its name from
a regional terraform-aws-s3-bucket call) and each kms_key_arn must be a symmetric
CMK in that same Region (KMS keys do not span Regions).

 cross_region_artifact_stores = {
 "us-west-2" = {
 bucket_name = "casey-pipeline-artifacts-usw2"
 kms_key_arn = "arn:aws:kms:us-west-2:123456789012:key/1234abcd-..."
 }
 }
EOT
 type = map(object({
 bucket_name = string
 kms_key_arn = string
 }))
 default = {}

 validation {
 condition = alltrue([for region, s in var.cross_region_artifact_stores: can(regex("^[a-z]{2}(-gov)?-[a-z]+-[0-9]$", region))])
 error_message = "Every cross_region_artifact_stores key must be a valid AWS Region code (e.g. us-west-2)."
 }

 validation {
 condition = alltrue([for region, s in var.cross_region_artifact_stores: can(regex("^arn:aws[a-zA-Z-]*:kms:[a-z0-9-]+:[0-9]{12}:(key|alias)/", s.kms_key_arn))])
 error_message = "Every cross_region_artifact_stores.kms_key_arn must be a valid KMS key or alias ARN."
 }
}

variable "triggers" {
 description = <<EOT
Map of Git-event trigger filters keyed by the source action name they apply to
(the map key becomes git_configuration.source_action_name — that action must
exist in the first stage). Each entry is rendered as one native `trigger`
block. V2-ONLY — requires pipeline_type = "V2"; leave empty ({}) for V1
pipelines or for V2 pipelines that should trigger on every commit (AWS injects
a default trigger in that case, surfaced via the trigger_all output).
provider_type is always "CodeStarSourceConnection" (the only value
CodePipeline currently accepts for trigger.provider_type).

 triggers = {
 "Source" = {
 push = {
 branches = { includes = ["main"] }
 }
 }
 }
EOT
 type = map(object({
 provider_type = optional(string, "CodeStarSourceConnection")
 pull_request = optional(object({
 events = optional(list(string), [])
 branches = optional(object({
 includes = optional(list(string), [])
 excludes = optional(list(string), [])
 }))
 file_paths = optional(object({
 includes = optional(list(string), [])
 excludes = optional(list(string), [])
 }))
 }))
 push = optional(object({
 branches = optional(object({
 includes = optional(list(string), [])
 excludes = optional(list(string), [])
 }))
 file_paths = optional(object({
 includes = optional(list(string), [])
 excludes = optional(list(string), [])
 }))
 tags = optional(object({
 includes = optional(list(string), [])
 excludes = optional(list(string), [])
 }))
 }))
 }))
 default = {}

 validation {
 condition = alltrue([for k, t in var.triggers: t.provider_type == "CodeStarSourceConnection"])
 error_message = "triggers[*].provider_type only supports the value \"CodeStarSourceConnection\"."
 }

 validation {
 condition = length(var.triggers) == 0 || var.pipeline_type == "V2"
 error_message = "triggers requires pipeline_type = \"V2\"."
 }

 validation {
 condition = alltrue([
 for k, t in var.triggers:
 alltrue([for e in try(t.pull_request.events, []): contains(["OPEN", "UPDATED", "CLOSED"], e)])
 ])
 error_message = "triggers[*].pull_request.events entries must be one of: OPEN, UPDATED, CLOSED."
 }
}

variable "pipeline_variables" {
 description = <<EOT
Map of pipeline-level variables keyed by variable name, each rendered as one
native `variable` block (referenced inside action configuration values as
#{variables.<name>}). V2-ONLY — requires pipeline_type = "V2". Leave empty
({}) for V1 pipelines.

 pipeline_variables = {
 Environment = { default_value = "staging", description = "Target deploy environment" }
 }
EOT
 type = map(object({
 default_value = optional(string)
 description = optional(string)
 }))
 default = {}

 validation {
 condition = length(var.pipeline_variables) == 0 || var.pipeline_type == "V2"
 error_message = "pipeline_variables requires pipeline_type = \"V2\"."
 }
}

###############################################################################
# Webhooks (legacy third-party trigger — child collection, for_each over map)
###############################################################################

variable "webhooks" {
 description = <<EOT
Map of legacy third-party webhook triggers keyed by a stable caller-chosen
name, each rendered as one aws_codepipeline_webhook targeting THIS pipeline
(target_pipeline is always this module's own pipeline name — not exposed as a
field). AWS now recommends CodeStarSourceConnection (via
aws_codestarconnections_connection, consumed only as a ConnectionArn string
inside stage.action.configuration) over webhooks for GitHub/GitHub Enterprise
Server/Bitbucket Cloud/GitLab — keep this map empty ({}) for new pipelines
using that pattern. Excludes authentication_configuration.secret_token — see
webhook_secret_tokens (sensitive), keyed by the same map key.

 webhooks = {
 github = {
 authentication = "GITHUB_HMAC"
 target_action = "Source"
 filter = [
 { json_path = "$.ref", match_equals = "refs/heads/{Branch}" }
 ]
 }
 }

Per-entry fields:
 - authentication: (Required) One of: IP, GITHUB_HMAC, UNAUTHENTICATED.
 - allowed_ip_range: (Optional) CIDR block. REQUIRED (by AWS) when authentication = IP.
 - filter: (Required) One or more { json_path, match_equals } blocks.
 - target_action: (Required) Name of the Source-stage action this webhook triggers.
 - tags: (Optional) Extra tags merged over module tags. Default {}.
EOT
 type = map(object({
 authentication = string
 allowed_ip_range = optional(string)
 filter = list(object({
 json_path = string
 match_equals = string
 }))
 target_action = string
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for k, w in var.webhooks: contains(["IP", "GITHUB_HMAC", "UNAUTHENTICATED"], w.authentication)])
 error_message = "webhooks[*].authentication must be one of: IP, GITHUB_HMAC, UNAUTHENTICATED."
 }

 validation {
 condition = alltrue([for k, w in var.webhooks: length(w.filter) >= 1])
 error_message = "Every webhooks entry must declare at least one filter block."
 }

 validation {
 condition = alltrue([for k, w in var.webhooks: w.authentication != "IP" || w.allowed_ip_range != null])
 error_message = "Every IP-authenticated webhook must set allowed_ip_range."
 }

 validation {
 condition = alltrue([for k, w in var.webhooks: w.authentication != "GITHUB_HMAC" || try(var.webhook_secret_tokens[k], null) != null])
 error_message = "Every GITHUB_HMAC webhook key must have a matching, non-null entry in webhook_secret_tokens."
 }
}

variable "webhook_secret_tokens" {
 description = <<EOT
Map of webhook shared-secret tokens keyed by the SAME key used in webhooks
(authentication_configuration.secret_token), kept in its own sensitive
variable rather than nested inside the webhooks object so this value never
flows into a non-sensitive output (Terraform has no per-field sensitivity
inside a complex-typed variable — isolating the secret is the only way to
keep webhook_arns/webhook_urls unmarked). REQUIRED for every webhooks entry
whose authentication = "GITHUB_HMAC"; ignored for IP / UNAUTHENTICATED
entries. Never emitted as a module output.
EOT
 type = map(string)
 default = {}
 sensitive = true
}

###############################################################################
# CodeStar Notifications rules (child collection — for_each over map)
###############################################################################

variable "notification_rules" {
 description = <<EOT
Map of pipeline execution state-change notification rules keyed by a stable
caller-chosen name, each rendered as one aws_codestarnotifications_notification_rule
targeting THIS pipeline (resource is always this module's own pipeline arn —
not exposed as a field). The target's own resource policy (e.g. the SNS topic
policy allowing codestar-notifications.amazonaws.com to sns:Publish) is the
target module's concern (terraform-aws-sns), not this module's.

 notification_rules = {
 slack = {
 event_type_ids = ["codepipeline-pipeline-pipeline-execution-failed", "codepipeline-pipeline-pipeline-execution-succeeded"]
 targets = [{ address = "<sns topic arn>" }]
 }
 }

Per-entry fields:
 - detail_type: (Optional) BASIC | FULL. Defaults to "FULL" (richer audit trail; secure baseline).
 - event_type_ids: (Required) One or more CodeStar Notifications event type ids.
 - status: (Optional) ENABLED | DISABLED. Defaults to "ENABLED" (matches provider default).
 - targets: (Required) One or more { address, type }; type defaults to "SNS".
 - tags: (Optional) Extra tags merged over module tags. Default {}.
EOT
 type = map(object({
 detail_type = optional(string, "FULL")
 event_type_ids = list(string)
 status = optional(string, "ENABLED")
 targets = list(object({
 address = string
 type = optional(string, "SNS")
 }))
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for k, n in var.notification_rules: contains(["BASIC", "FULL"], n.detail_type)])
 error_message = "notification_rules[*].detail_type must be one of: BASIC, FULL."
 }

 validation {
 condition = alltrue([for k, n in var.notification_rules: contains(["ENABLED", "DISABLED"], n.status)])
 error_message = "notification_rules[*].status must be one of: ENABLED, DISABLED."
 }

 validation {
 condition = alltrue([for k, n in var.notification_rules: length(n.event_type_ids) >= 1])
 error_message = "Every notification_rules entry must declare at least one event_type_ids value."
 }

 validation {
 condition = alltrue([for k, n in var.notification_rules: length(n.targets) >= 1])
 error_message = "Every notification_rules entry must declare at least one target (AWS requires at least one target on creation)."
 }

 validation {
 condition = alltrue(flatten([
 for k, n in var.notification_rules: [
 for t in n.targets: contains(["SNS", "AWSChatbotSlack", "AWSChatbotMicrosoftTeams"], t.type)
 ]
 ]))
 error_message = "notification_rules[*].targets[*].type must be one of: SNS, AWSChatbotSlack, AWSChatbotMicrosoftTeams."
 }
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to every taggable resource in this module
(aws_codepipeline, aws_codepipeline_webhook, aws_codestarnotifications_notification_rule).
These merge with provider-level default_tags; resource tags win on key
conflict. Per-webhook and per-notification-rule tags merge over these. The
computed tags_all output reflects the merged set on the pipeline itself.
EOT
 type = map(string)
 default = {}
}
