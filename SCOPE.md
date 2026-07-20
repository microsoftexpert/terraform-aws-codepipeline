# terraform-aws-codepipeline — SCOPE

Composite module for a secure-by-default AWS CodePipeline continuous-delivery
pipeline — the keystone pipeline resource plus its optional legacy webhook
trigger and CodeStar Notifications integration — so a single module call
yields a pipeline whose artifact store is encrypted with a customer-managed
KMS key and whose service role is wired in by reference, never created here.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_codepipeline.this`

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_codepipeline` — keystone; stages/actions are native nested blocks
  (`stage` → `action`), not a `for_each`-driven child collection — the
  provider schema models the pipeline graph as an ordered list of blocks, so
  `var.stages` is a `list(object(...))` rendered with `dynamic "stage"` /
  `dynamic "action"`, preserving caller-specified order
- `aws_codepipeline_webhook` — legacy third-party (e.g. generic GitHub OAuth)
  webhook trigger; `for_each` over `map(object(...))` keyed by a
  caller-supplied stable name
- `aws_codestarnotifications_notification_rule` — pipeline execution
  state-change notifications; `for_each` over `map(object(...))` keyed by a
  caller-supplied stable name

## Out-of-scope resources (consumed by reference)

Referenced by `arn`/`id`, never created here:

- Pipeline service role — `aws_iam_role` + its policy documents (from
  `terraform-aws-iam-role` / `terraform-aws-iam-policy`); this module only consumes
  `role_arn` and documents the `iam:PassRole` requirement, it never creates
  or attaches policy to the role
- S3 artifact bucket — `aws_s3_bucket` (from `terraform-aws-s3-bucket`, Phase 1);
  the bucket, its versioning, public-access-block, and bucket policy
  (including the `aws:SecureTransport` deny and cross-account grants) are
  entirely the sibling module's concern
- KMS CMK for artifact-store encryption — `aws_kms_key` / `aws_kms_alias`
  (from `terraform-aws-kms`); this module only consumes `kms_key_arn` and wires
  it into `artifact_store.encryption_key`
- SNS topic for notifications — `aws_sns_topic` + its topic policy allowing
  `codestar-notifications.amazonaws.com` to `sns:Publish` (from
  `terraform-aws-sns`, Phase 2); this module only consumes the topic `arn` as a
  `target`
- `aws_codestarconnections_connection` (a.k.a. CodeConnections) — the
  AWS-recommended, non-webhook mechanism for GitHub/Bitbucket/GitLab source
  actions (`provider = "CodeStarSourceConnection"`); owned by a future
  `terraform-aws-codeconnections` (or `terraform-aws-codestarconnections`) module
  and consumed here only as a `ConnectionArn` string inside a `stage.action`
  `configuration` map — this module never creates a connection
- `aws_codebuild_project`, `aws_codedeploy_app`/`deployment_group`,
  `aws_ecs_service`, `aws_lambda_function`, CloudFormation stacks, etc. — the
  actual build/deploy targets a pipeline action invokes; referenced only by
  name/ARN inside `stage.action.configuration`, never created here
- `aws_codepipeline_custom_action_type` — custom action type definitions are
  a distinct, rarely-used resource and are deliberately out of scope

## Consumes

| Input | Type | Source module |
|---|---|---|
| `role_arn` | string (required) | `terraform-aws-iam-role` — pipeline service role assumable by `codepipeline.amazonaws.com`; caller's Terraform identity needs `iam:PassRole` on this arn |
| `artifact_store.location` (bucket name) | string (required) | `terraform-aws-s3-bucket` — bucket **name**, not arn (the provider argument is the bucket name) |
| `artifact_store.encryption_key.id` (KMS key) | string (required for secure default) | `terraform-aws-kms` — key `arn` or `id`; **must be a symmetric CMK** (CodePipeline does not support asymmetric KMS keys) |
| `notification_target_arn` | string (optional, per notification rule) | `terraform-aws-sns` (Phase 2) — SNS topic `arn`; the topic's own policy must separately allow `codestar-notifications.amazonaws.com` to publish |
| `codestar_connection_arn` (pass-through only) | string (optional, embedded in `stage.action.configuration`) | future `terraform-aws-codeconnections` — not a typed module variable, just documented as a common `configuration` value for `CodeStarSourceConnection` actions |

## Required IAM permissions

> ⚠️ **`iam:PassRole` is mandatory and the single most important entry in this
> table.** CodePipeline does not assume `role_arn` on its own — the principal
> running `terraform apply` must be allowed to pass that specific role ARN to
> `codepipeline.amazonaws.com`, or `CreatePipeline` fails with an
> `AccessDenied` / `InvalidStructureException` on `role_arn`. Scope the
> `iam:PassRole` statement to the exact role ARN (never `Resource: "*"`), and
> add a `iam:PassedToService` condition key of `codepipeline.amazonaws.com`
> where the identity's policy supports it.

Least-privilege actions the Terraform identity needs:

| Action | Required for | Notes |
|---|---|---|
| `iam:PassRole` | Passing `role_arn` (pipeline service role) to CodePipeline at `CreatePipeline`/`UpdatePipeline` time | **Mandatory.** Scope to the specific role arn; add `iam:PassedToService = codepipeline.amazonaws.com` condition |
| `codepipeline:CreatePipeline`, `codepipeline:UpdatePipeline`, `codepipeline:DeletePipeline`, `codepipeline:GetPipeline`, `codepipeline:GetPipelineState`, `codepipeline:ListPipelines`, `codepipeline:TagResource`, `codepipeline:UntagResource` | Pipeline lifecycle + tagging | — |
| `codepipeline:PutWebhook`, `codepipeline:DeleteWebhook`, `codepipeline:DeregisterWebhookWithThirdParty`, `codepipeline:RegisterWebhookWithThirdParty`, `codepipeline:ListWebhooks` | `aws_codepipeline_webhook` lifecycle | Only needed when `webhooks` is non-empty |
| `codestar-notifications:CreateNotificationRule`, `codestar-notifications:DeleteNotificationRule`, `codestar-notifications:UpdateNotificationRule`, `codestar-notifications:DescribeNotificationRule`, `codestar-notifications:ListNotificationRules`, `codestar-notifications:ListTagsForResource`, `codestar-notifications:TagResource`, `codestar-notifications:UntagResource` | `aws_codestarnotifications_notification_rule` lifecycle | Only needed when `notification_rules` is non-empty |
| `kms:DescribeKey` | Validating the supplied CMK during plan/apply | Terraform identity only; the pipeline's own use of the key is authorized via the CMK's key policy / grants, not this identity |

### Transitive-permissions gotcha (the pipeline's OWN service role, not the caller's identity)

> ⚠️ This module does not create or attach any policy to `role_arn` — that is
> `terraform-aws-iam-role`'s / the caller's job — but the SCOPE.md flags this
> prominently because it is the single most common CodePipeline failure mode
> in the field, directly analogous to the CloudFormation module's
> transitive-permissions gotcha.

The pipeline's **service role** (`role_arn`) needs permissions far broader
than anything this module's resources touch, because CodePipeline actions
invoke other services **on the pipeline's behalf**, at pipeline-execution
time, using that role:

- **S3 artifact bucket:** `s3:GetObject`, `s3:GetObjectVersion`,
  `s3:GetBucketVersioning`, `s3:PutObject` (`s3:PutObjectAcl` only if the
  bucket ACL model requires it) on the bucket and `/*`
- **KMS CMK:** `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey`,
  `kms:DescribeKey` on the artifact-store CMK (also requires the CMK's own
  key policy to grant the service role — a second, independent grant surface)
- **CodeStarSourceConnection actions:** `codestar-connections:UseConnection`
  (or `codeconnections:UseConnection`) on the connection ARN
- **CodeBuild actions:** `codebuild:BatchGetBuilds`, `codebuild:StartBuild`
  (and `StartBuildBatch`/`BatchGetBuildBatches` for batch builds)
- **CodeDeploy actions:** `codedeploy:CreateDeployment`,
  `codedeploy:GetApplication*`, `codedeploy:GetDeployment*`,
  `codedeploy:RegisterApplicationRevision`
- **ECS deploy / blue-green actions:** `ecs:DescribeServices`,
  `ecs:RegisterTaskDefinition`, `ecs:UpdateService`, plus **its own
  `iam:PassRole`** for the ECS task role/execution role — a second,
  nested PassRole hop
- **CloudFormation deploy actions:** near-full `cloudformation:*` on the
  target stack, **plus `iam:PassRole`** for whatever role CloudFormation
  assumes to create/update resources — the same nested-PassRole pattern as
  ECS, and the reason this is called out as directly analogous to the
  CloudFormation module's own transitive-permissions gotcha
- **Lambda invoke actions:** `lambda:InvokeFunction`
- **SNS (manual approval notifications):** `sns:Publish` if approval actions
  notify a topic directly (distinct from the CodeStar Notifications
  integration this module manages)

Each action type in the [CodePipeline action reference] documents its own
minimum service-role policy; the caller must union the statements for every
action type used across every stage. This module intentionally does not
generate that policy — it is out of scope for a module whose blast radius is
the pipeline resource itself, and the policy shape depends entirely on which
actions a given pipeline uses.

## AWS Prerequisites

- **No service-linked role** required for `aws_codepipeline`,
  `aws_codepipeline_webhook`, or `aws_codestarnotifications_notification_rule`.
- **Artifact store bucket must pre-exist** (from `terraform-aws-s3-bucket`) in
  the **same region as the pipeline** for single-region pipelines;
  cross-region pipelines require one artifact store **per region** with a
  `region` argument on each `artifact_store` block, each pointing to a bucket
  in that region.
- **KMS CMK must be symmetric.** CodePipeline does not support asymmetric KMS
  keys for artifact-store encryption; the CMK's key policy must separately
  grant `kms:Decrypt`/`kms:GenerateDataKey`/`kms:Encrypt` to the pipeline
  service role (and to any cross-account principal for cross-account
  pipelines).
- **Pipeline service role trust policy** must trust
  `codepipeline.amazonaws.com` (`sts:AssumeRole`); provided by
  `terraform-aws-iam-role`, not this module.
- **V1 vs V2 pipeline type:** `trigger` and `variable` blocks are valid **only**
  when `pipeline_type = "V2"`; `QUEUED`/`PARALLEL` `execution_mode` values
  likewise require V2. V1 remains the provider default.
- **Webhooks are a legacy integration path.** `aws_codepipeline_webhook`
  (with `GITHUB_HMAC`/`IP`/`UNAUTHENTICATED` authentication) backs the older
  OAuth-based GitHub source action. AWS now recommends
  `CodeStarSourceConnection` (via a CodeStarConnections/CodeConnections
  resource) for GitHub, GitHub Enterprise Server, Bitbucket Cloud, GitLab.com,
  and GitLab self-managed — no webhook resource is needed with that pattern.
  Keep `webhooks` empty for new pipelines using CodeStarSourceConnection.
- **Quotas** (confirmed against the AWS CodePipeline quotas page, all per Region
  and increasable except where noted):
  - **1,000** total pipelines per account (polling **and** event-based pipelines
    both count against this).
  - **300** pipelines set to polling for source changes (fixed, cannot be
    increased — migrate to event-based `CodeStarSourceConnection` sources
    instead of raising a request).
  - **300** webhooks per account.
  - **50** custom action types per account.
  - Action/artifact/pipeline **names** ≤ 100 characters, restricted to
    `[A-Za-z0-9.@_-]` (enforced here via `var.name`'s validation block).
  - Action timeouts (non-configurable defaults): CloudFormation deploy 3 days,
    CodeDeploy/ECS blue-green 5 days, Lambda invoke 24h, manual approval 7 days
    (account-level default, overridable per action 5 min–60 days), all other
    action types 1 hour.
  - CodePipeline is available only in a subset of AWS Regions (not every
    Region hosting other services) — confirm pipeline availability in the
    target Region before wiring a cross-region `cross_region_artifact_stores`
    entry.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Pipeline id (same as `name`) | reference / lookups |
| `arn` | Pipeline ARN (`arn:aws:codepipeline:<region>:<account>:<name>`) — cross-resource reference type | IAM policy `Resource` elements, `aws_codestarnotifications_notification_rule.resource` (this module wires it internally) |
| `name` | Pipeline name | `aws_codepipeline_webhook.target_pipeline`, dashboards, CLI/console lookups |
| `trigger_all` | Full list of triggers actually in effect, including any AWS-injected default trigger on a V2 pipeline with no explicit `trigger` block | audit / confirming "trigger on every commit" resolved as expected |
| `tags_all` | All tags incl. provider `default_tags` | governance/audit |
| `webhook_arns` / `webhook_urls` | Map keyed by the caller's webhook key → ARN / POST-target URL | third-party webhook registration (e.g. a `github_repository_webhook` in a sibling GitHub-provider module) |
| `notification_rule_arns` | Map keyed by the caller's notification-rule key → rule ARN | audit / reference |

## Provider gotchas

- **`stage`/`action` are ordered nested blocks, not a keyed collection.**
  Terraform's `dynamic "stage"`/`dynamic "action"` blocks preserve list order,
  so `var.stages` is modeled as `list(object(...))` with a nested
  `list(object(...))` for actions — reordering the list reorders the pipeline
  graph. There is no natural stable key for `for_each` here the way there is
  for VPC subnets; list order **is** the semantic key.
- **Minimum two stages required**, and the first stage must contain only
  Source actions — the provider does not enforce this at plan time, but
  `CreatePipeline` rejects a pipeline that violates it.
- **`artifact_store.location` is the S3 bucket NAME, not the ARN** — a common
  copy-paste mistake when wiring from `terraform-aws-s3-bucket`, which emits
  `arn` as its primary output.
- **Only `S3` is a valid `artifact_store.type`** and only `KMS` is a valid
  `encryption_key.type` — both are effectively constants today, but the
  provider models them as free-text strings, so this module applies
  `validation {}` blocks to close the value set.
- **Symmetric KMS keys only.** Supplying an asymmetric CMK's ARN fails at
  pipeline execution time (artifact encrypt/decrypt), not at `terraform
  apply` time — the provider schema cannot catch this, only a runtime error
  surfaces it.
- **`aws_codepipeline_webhook`'s `id` AND `arn` are both the webhook ARN** —
  there is no separate short id, unlike most resources in this library.
- **`aws_codestarnotifications_notification_rule`'s `id` AND `arn` are also
  both the rule ARN** — same pattern as the webhook resource.
- **`DetectChanges` configuration key.** For `CodeStarSourceConnection`
  source actions, the `configuration` map's `DetectChanges` key
  (default `true`) controls whether CodePipeline auto-starts on new commits;
  it is a free-form map entry, not a typed provider argument, so this module
  cannot validate it — document it in the README example.
- **Cross-region pipelines need one `artifact_store` per region** (each with
  its own `region` argument and its own regional S3 bucket) — a single-region
  pipeline must NOT set `artifact_store.region`.
- **`tags` vs `tags_all`.** `var.tags` flows to every taggable resource in the
  composite (`aws_codepipeline`, `aws_codepipeline_webhook`,
  `aws_codestarnotifications_notification_rule`); `tags_all` is the computed
  merge over provider `default_tags` (resource tags win). `default_tags` is
  the **caller's** provider-block concern.
- **Destroy ordering.** Deleting a pipeline does not delete its artifact
  bucket contents, its service role, its KMS key, or any resource an action
  deployed (CodeBuild projects, CloudFormation stacks, ECS services) — those
  are owned by sibling modules/resources and must be cleaned up
  independently.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Artifact store encryption | Customer-managed KMS key **required** — `kms_key_arn` has no default and `artifact_store.encryption_key` is always rendered | not opt-out for the primary artifact store — supply an AWS-managed-key-backed alias if a CMK is genuinely undesired; there is no "no encryption" mode since S3 default encryption always applies at minimum |
| Cross-account / cross-region key sharing | Documented requirement that the CMK's key policy grant the pipeline service role (and any cross-account principal) — not enforced by this module | caller manages the CMK key policy in `terraform-aws-kms` |
| Webhook authentication | `authentication_configuration.secret_token` lives in its own `sensitive = true` variable (`webhook_secret_tokens`, keyed the same as `webhooks`) rather than nested inside the non-sensitive `webhooks` map — Terraform has no per-field sensitivity inside a complex-typed variable, so isolating the secret is the only way to keep `webhook_arns`/`webhook_urls` unmarked. Never emitted as an output. | none — secret-bearing inputs are always isolated and marked sensitive |
| Artifact-store / encryption-key type | `artifact_store_type` ("S3") and `artifact_store_encryption_key_type` ("KMS") are closed-value-set variables (`validation {}` pins them to the only value AWS currently accepts) rather than hardcoded literals, per this module suite's "no loose free string for a closed value set" rule | none today — both variables exist only so a future AWS-added store/key type is a variable-value change, not a module change |
| Least-privilege IAM | Module never creates or widens the pipeline service role's policy; `iam:PassRole` is documented as the caller-identity's minimum, not broadened to `Resource: "*"` | none — this is a hard invariant, not a toggle |
| Notification detail | `detail_type` defaults to `"FULL"` (richer audit trail) | set `detail_type = "BASIC"` per rule for lower-volume, summary-only notifications |

## Design decisions

- The pipeline's service role, artifact S3 bucket, and KMS CMK are
  deliberately **excluded** from this module — each is a distinct blast
  radius owned by a purpose-built sibling module
  (`terraform-aws-iam-role`, `terraform-aws-s3-bucket`, `terraform-aws-kms`), and
  co-locating them here would force every pipeline consumer to also own
  bucket lifecycle/versioning and key rotation policy, which are orthogonal
  concerns.
- Webhooks and notification rules are modeled as `for_each` child
  collections (`map(object(...))`) because, unlike pipeline stages, they have
  no inherent order and a natural caller-chosen stable key (e.g. a webhook
  per third-party integration, a notification rule per Slack/SNS target).
- Pipeline stages/actions are modeled as an ordered `list(object(...))`
  instead of a map, breaking from the library's usual `for_each`-over-map
  convention, because pipeline execution order is part of the resource's
  semantics — the provider schema itself encodes stages and actions as
  ordered blocks, and reordering them changes pipeline behavior, so a stable
  map key would obscure rather than clarify caller intent.
- `aws_codepipeline_custom_action_type` and the CodeStarConnections resource
  are excluded to keep this module's scope to "the pipeline and its two
  small satellite resources" — both are independently reusable across many
  pipelines and belong in their own modules.
- `aws_codepipeline_webhook.target_pipeline` and
  `aws_codestarnotifications_notification_rule.resource` are always wired
  internally to this module's own `aws_codepipeline.this.name` / `.arn` —
  neither is exposed as a variable — because both satellite resources exist
  in this module's scope specifically to serve THIS pipeline; a webhook or
  notification rule for a different pipeline belongs in that pipeline's own
  module call.
- `cross_region_artifact_stores`, `webhooks`, `notification_rules`,
  `triggers`, and `pipeline_variables` are all `map(object(...))` keyed by a
  stable caller-chosen string (Region code, integration name, variable name,
  or source-action name respectively) — each has a natural, order-independent
  key, unlike `stages`/`action`, which is the only genuinely ordered
  collection in this module.
