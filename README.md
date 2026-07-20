# 🟧 AWS **CodePipeline** Terraform Module

> **Secure-by-default AWS CodePipeline continuous-delivery pipeline** — the keystone pipeline resource plus its optional legacy webhook trigger and CodeStar Notifications integration, with an artifact store that is ALWAYS encrypted with a customer-managed KMS key and a service role wired in by reference, never created here. Built for the AWS provider **v6.x**.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC)
![aws](https://img.shields.io/badge/aws-6.x-FF9900)
![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![type](https://img.shields.io/badge/type-composite-8957E5)
![resources](https://img.shields.io/badge/resources-3-2E7D32)

---

## 🧩 Overview

- 🏗️ Provisions an **`aws_codepipeline`** keystone with ordered stages/actions rendered from a **list** (not `for_each`) — pipeline execution order is part of the resource's semantics, so list order **is** the graph.
- 🔐 **Artifact store encryption is non-negotiable.** `kms_key_arn` is a required variable and `artifact_store.encryption_key` is always rendered — there is no "no encryption" mode for the primary store.
- 🪪 **The service role is consumed, never created.** `role_arn` is required and wired straight through to `codepipeline.amazonaws.com`; this module documents (but never widens) the `iam:PassRole` and transitive-permissions requirements that role needs.
- 🌍 **Cross-region ready.** `cross_region_artifact_stores` renders one additional `artifact_store` block per Region an action runs in, alongside the primary (home-Region) store.
- 🪝 Optional **legacy webhook triggers** (`aws_codepipeline_webhook`) and **CodeStar Notifications rules** (`aws_codestarnotifications_notification_rule`) as `for_each` child collections keyed by a caller-chosen stable name.
- 🚦 **V2 pipeline support** — `trigger` (Git-event filters) and `variable` (pipeline-level variables) blocks are rendered only when `pipeline_type = "V2"`, gated by validation blocks that catch a V1/V2 mismatch at `terraform plan`, not at `apply`.
- 🔒 **Webhook secrets isolated.** `authentication_configuration.secret_token` lives in its own `sensitive = true` variable (`webhook_secret_tokens`), never nested inside a non-sensitive output-producing map.
- 🏷️ **Universal tagging** — `var.tags` flows to every taggable resource in the composite; `tags_all` surfaced as an output.

> 💡 **Why it matters:** CodePipeline is the orchestration seam between source control and every deploy target in the estate (CodeBuild, CodeDeploy, ECS, Lambda, CloudFormation). Getting the artifact-store encryption and the `iam:PassRole` boundary right here closes off the most common CodePipeline misconfiguration in the field — a service role with more reach than the caller who created it.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

`terraform-aws-codepipeline` sits at the orchestration layer — it consumes a role, a bucket name, and a CMK from three foundation modules, and its resources are invoked at execution time by build/deploy targets it never creates.

```mermaid
flowchart LR
 iam["terraform-aws-iam-role"]
 s3["terraform-aws-s3-bucket"]
 kms["terraform-aws-kms"]
 sns["terraform-aws-sns"]
 cc["terraform-aws-codeconnections<br/>(future, Phase 5)"]
 cp["terraform-aws-codepipeline"]
 cb["aws_codebuild_project<br/>(out-of-scope, by name)"]
 cd["aws_codedeploy_*<br/>(out-of-scope, by name)"]
 ecs["aws_ecs_service<br/>(out-of-scope, by name)"]
 cfn["CloudFormation stack<br/>(out-of-scope, by name)"]
 gh["github_repository_webhook<br/>(sibling GitHub-provider module)"]

 iam -- "role_arn (+ iam:PassRole)" --> cp
 s3 -- "artifact_store_bucket_name" --> cp
 kms -- "kms_key_arn (CMK)" --> cp
 cc -. "ConnectionArn (config passthrough)".-> cp
 sns -. "notification_rules[*].targets[*].address".-> cp

 cp -. "stage.action.configuration (invoked at execution time, not created)".-> cb
 cp -. "stage.action.configuration".-> cd
 cp -. "stage.action.configuration".-> ecs
 cp -. "stage.action.configuration".-> cfn
 cp -- "webhook_urls" --> gh

 style cp fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

---

## 🧬 What this module builds

```mermaid
flowchart TB
 subgraph MOD["terraform-aws-codepipeline"]
 cp["aws_codepipeline.this<br/>(keystone)"]

 subgraph AS["Artifact stores"]
 as1["artifact_store<br/>(primary, S3 + KMS, always encrypted)"]
 as2["dynamic artifact_store<br/>(cross_region_artifact_stores, per Region)"]
 end

 subgraph ST["Ordered stages (list, not for_each)"]
 stg["dynamic stage -> dynamic action<br/>(before_entry / on_success / on_failure)"]
 end

 subgraph V2["V2-only blocks"]
 trg["dynamic trigger<br/>(var.triggers, gated to pipeline_type=V2)"]
 pv["dynamic variable<br/>(var.pipeline_variables, gated to pipeline_type=V2)"]
 end

 wh["aws_codepipeline_webhook.this<br/>for_each var.webhooks"]
 nr["aws_codestarnotifications_notification_rule.this<br/>for_each var.notification_rules"]

 cp --> as1
 cp --> as2
 cp --> stg
 cp --> trg
 cp --> pv
 cp -. "target_pipeline = cp.name".-> wh
 cp -. "resource = cp.arn".-> nr
 end

 style cp fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

| Resource | Role | Cardinality |
|---|---|---|
| `aws_codepipeline.this` | Keystone pipeline | 1 |
| `aws_codepipeline_webhook.this` | Legacy third-party webhook trigger | per `webhooks` entry |
| `aws_codestarnotifications_notification_rule.this` | Pipeline execution state-change notifications | per `notification_rules` entry |

---

## ✅ Provider / Versions

| Requirement | Version |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/aws` | `>= 6.0, < 7.0` |

No `provider {}` block is declared inside the module — the caller's configured provider (and its region/credentials) is inherited. No `region` variable is exposed; cross-region artifact stores are modeled as per-Region `artifact_store` blocks on the single pipeline resource, not as a module-wide region override.

---

## 🔑 Required IAM Permissions

> ⚠️ **`iam:PassRole` is mandatory and the single most important entry in this table.** CodePipeline does not assume `role_arn` on its own — the principal running `terraform apply` must be allowed to pass that specific role ARN to `codepipeline.amazonaws.com`, or `CreatePipeline`/`UpdatePipeline` fails with `AccessDenied` on `role_arn`. Scope the `iam:PassRole` statement to the exact role ARN (never `Resource: "*"`), and add an `iam:PassedToService = codepipeline.amazonaws.com` condition where the identity's policy supports it.

Least-privilege actions the **Terraform execution identity** needs:

| Action | Required for | Notes |
|---|---|---|
| `iam:PassRole` | Passing `role_arn` to CodePipeline at `CreatePipeline`/`UpdatePipeline` time | **Mandatory.** Scope to the specific role ARN; add `iam:PassedToService` condition |
| `codepipeline:CreatePipeline`, `codepipeline:UpdatePipeline`, `codepipeline:DeletePipeline`, `codepipeline:GetPipeline`, `codepipeline:GetPipelineState`, `codepipeline:ListPipelines`, `codepipeline:TagResource`, `codepipeline:UntagResource` | Pipeline lifecycle + tagging | — |
| `codepipeline:PutWebhook`, `codepipeline:DeleteWebhook`, `codepipeline:DeregisterWebhookWithThirdParty`, `codepipeline:RegisterWebhookWithThirdParty`, `codepipeline:ListWebhooks` | `aws_codepipeline_webhook` lifecycle | Only needed when `webhooks` is non-empty |
| `codestar-notifications:CreateNotificationRule`, `codestar-notifications:DeleteNotificationRule`, `codestar-notifications:UpdateNotificationRule`, `codestar-notifications:DescribeNotificationRule`, `codestar-notifications:ListNotificationRules`, `codestar-notifications:ListTagsForResource`, `codestar-notifications:TagResource`, `codestar-notifications:UntagResource` | `aws_codestarnotifications_notification_rule` lifecycle | Only needed when `notification_rules` is non-empty |
| `kms:DescribeKey` | Validating the supplied CMK during plan/apply | Terraform identity only — the pipeline's *own* use of the key is authorized via the CMK's key policy / grants, not this identity |

> ℹ️ **No service-linked role is auto-created** by any resource in this module. The module itself creates **zero IAM policy or role resources** — it only *consumes* `role_arn` by reference.

### ⚠️ Transitive-permissions gotcha — the pipeline's OWN service role, not the caller's identity

This module never creates or attaches policy to `role_arn` — that is `terraform-aws-iam-role`'s / the caller's job — but this is flagged prominently because it is the **single most common CodePipeline failure mode in the field**, directly analogous to a CloudFormation deploy-role gap. The pipeline's **service role** needs permissions far broader than anything this module's resources touch, because CodePipeline actions invoke other services **on the pipeline's behalf, at execution time**, using that role:

| Action target | Permissions the SERVICE ROLE needs |
|---|---|
| S3 artifact bucket | `s3:GetObject`, `s3:GetObjectVersion`, `s3:GetBucketVersioning`, `s3:PutObject` on the bucket and `/*` |
| KMS CMK (artifact store) | `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey`, `kms:DescribeKey` — **plus** the CMK's own key policy must independently grant the role, a second grant surface |
| `CodeStarSourceConnection` source actions | `codestar-connections:UseConnection` (or `codeconnections:UseConnection`) on the connection ARN |
| CodeBuild actions | `codebuild:BatchGetBuilds`, `codebuild:StartBuild` (+ `StartBuildBatch`/`BatchGetBuildBatches` for batch builds) |
| CodeDeploy actions | `codedeploy:CreateDeployment`, `codedeploy:GetApplication*`, `codedeploy:GetDeployment*`, `codedeploy:RegisterApplicationRevision` |
| ECS deploy / blue-green actions | `ecs:DescribeServices`, `ecs:RegisterTaskDefinition`, `ecs:UpdateService`, **plus its own nested `iam:PassRole`** for the ECS task/execution role |
| CloudFormation deploy actions | near-full `cloudformation:*` on the target stack, **plus its own nested `iam:PassRole`** for whatever role CloudFormation assumes — the same nested-PassRole pattern as ECS |
| Lambda invoke actions | `lambda:InvokeFunction` |
| SNS (manual-approval notifications) | `sns:Publish`, distinct from the CodeStar Notifications integration this module manages |

Union the statements for every action type actually used across every stage into the service role's policy — **outside** this module. This module's blast radius stops at the pipeline resource itself.

---

## 📋 AWS Prerequisites

- **No service-linked role** required for `aws_codepipeline`, `aws_codepipeline_webhook`, or `aws_codestarnotifications_notification_rule`.
- **Artifact store bucket must pre-exist** (from `terraform-aws-s3-bucket`) in the **same Region as the pipeline** for the primary store; cross-region pipelines need one additional bucket **per Region** wired via `cross_region_artifact_stores`.
- **KMS CMK must be symmetric.** CodePipeline does not support asymmetric KMS keys for artifact-store encryption; the CMK's key policy must separately grant `kms:Decrypt`/`kms:GenerateDataKey`/`kms:Encrypt` to the pipeline service role (and to any cross-account principal for cross-account pipelines).
- **Pipeline service role trust policy** must trust `codepipeline.amazonaws.com` (`sts:AssumeRole`) — provided by `terraform-aws-iam-role`, not this module.
- **V1 vs V2:** `trigger` and `variable` blocks, and `QUEUED`/`PARALLEL` `execution_mode`, are valid only when `pipeline_type = "V2"` — enforced here via cross-variable `validation {}` blocks. V1 is the provider default.
- **Webhooks are a legacy integration path.** AWS now recommends `CodeStarSourceConnection` (a CodeConnections resource, consumed here only as a `ConnectionArn` string) for GitHub/GitHub Enterprise Server/Bitbucket Cloud/GitLab — keep `webhooks` empty for new pipelines using that pattern.
- **Region availability:** CodePipeline is available only in a subset of AWS Regions — confirm before wiring `cross_region_artifact_stores` at a Region CodePipeline doesn't support.
- **Quotas** (per Region, increasable except where noted; confirmed against the AWS CodePipeline quotas page):
 - **1,000** total pipelines per account (polling and event-based pipelines both count).
 - **300** pipelines set to polling for source changes — **fixed, cannot be increased**; migrate to event-based `CodeStarSourceConnection` sources instead.
 - **300** webhooks per account.
 - **50** custom action types per account.
 - Action/artifact/pipeline names ≤ 100 characters, restricted to `[A-Za-z0-9.@_-]` — enforced here via `var.name`'s validation block.
 - Non-configurable action timeout defaults: CloudFormation deploy 3 days, CodeDeploy/ECS blue-green 5 days, Lambda invoke 24h, manual approval 7 days (account default, overridable 5 min–60 days per action), all other actions 1 hour.

---

## 📁 Module Structure

```
terraform-aws-codepipeline/
├── providers.tf # terraform{} + required_providers (aws >= 6.0, < 7.0); no provider block
├── variables.tf # name, role_arn, artifact store, stages, V2 blocks, webhooks, notifications, tags
├── main.tf # aws_codepipeline.this + aws_codepipeline_webhook.this + aws_codestarnotifications_notification_rule.this
├── outputs.tf # id + arn + name, trigger_all, webhook/notification maps, tags_all
├── README.md # this file
└── SCOPE.md # in/out-of-scope, IAM, prerequisites, emits, gotchas
```

---

## ⚙️ Quick Start

```hcl
module "pipeline_role" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-iam-role?ref=v1.0.0"
  name   = "casey-app-pipeline"
  # trust policy: codepipeline.amazonaws.com — see terraform-aws-iam-role docs
}

module "artifact_bucket" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"
  name   = "casey-app-pipeline-artifacts"
}

module "artifact_kms" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-kms?ref=v1.0.0"
  alias  = "casey/app-pipeline-artifacts"
}

module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"

  name     = "casey-app"
  role_arn = module.pipeline_role.arn # wired from terraform-aws-iam-role

  artifact_store_bucket_name = module.artifact_bucket.name # BUCKET NAME, not.arn
  kms_key_arn                = module.artifact_kms.arn     # wired from terraform-aws-kms

  stages = [
    {
      name = "Source"
      action = [{
        name             = "Source"
        category         = "Source"
        owner            = "AWS"
        provider         = "CodeStarSourceConnection"
        version          = "1"
        output_artifacts = ["source_output"]
        configuration = {
          ConnectionArn    = "<codestar connection arn>"
          FullRepositoryId = "my-org/my-repo"
          BranchName       = "main"
        }
      }]
    },
    {
      name = "Build"
      action = [{
        name             = "Build"
        category         = "Build"
        owner            = "AWS"
        provider         = "CodeBuild"
        version          = "1"
        input_artifacts  = ["source_output"]
        output_artifacts = ["build_output"]
        configuration    = { ProjectName = "casey-app-build" }
      }]
    }
  ]
}
```

> ⚠️ Pin the source with `?ref=v1.0.0` — never a branch. `role_arn`, `artifact_store_bucket_name`, and `kms_key_arn` are all required; there is no encryption opt-out for the primary artifact store.

---

## 🔌 Cross-Module Contract

### Consumes

| Input | Type | Source module |
|---|---|---|
| `role_arn` | `string` (ARN, required) | `terraform-aws-iam-role` — pipeline service role; caller's Terraform identity needs `iam:PassRole` on this ARN |
| `artifact_store_bucket_name` | `string` (bucket **name**, required) | `terraform-aws-s3-bucket` — the `name` output, **not** `arn` |
| `kms_key_arn` | `string` (ARN, required) | `terraform-aws-kms` — must be a symmetric CMK |
| `cross_region_artifact_stores[*].kms_key_arn` | `string` (ARN, optional) | `terraform-aws-kms` (a Region-local CMK per entry) |
| `notification_rules[*].targets[*].address` | `string` (ARN, optional) | `terraform-aws-sns` — the topic's own policy must separately allow `codestar-notifications.amazonaws.com` to publish |
| `stages[*].action[*].configuration.ConnectionArn` (pass-through only) | `string` (free-form config value) | future `terraform-aws-codeconnections` — not a typed variable |

### Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Pipeline id (same as `name`) | reference / lookups |
| `arn` | Pipeline ARN — cross-resource reference type | IAM policy `Resource` elements |
| `name` | Pipeline name | third-party webhook registration, dashboards |
| `trigger_all` | All triggers actually in effect, incl. any AWS-injected V2 default | audit |
| `webhook_arns` / `webhook_urls` | Map keyed by webhook key → ARN / POST-target URL | a sibling `github_repository_webhook` module |
| `notification_rule_arns` | Map keyed by rule key → rule ARN | audit / reference |
| `tags_all` | All tags incl. provider `default_tags` | governance/audit |

---

## 📚 Example Library

<details>
<summary><b>1 · Minimal — source → build → deploy pipeline</b></summary>

```hcl
module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"

  name     = "casey-minimal"
  role_arn = module.pipeline_role.arn # terraform-aws-iam-role

  artifact_store_bucket_name = module.artifact_bucket.name # terraform-aws-s3-bucket (name, not arn)
  kms_key_arn                = module.artifact_kms.arn     # terraform-aws-kms

  stages = [
    {
      name = "Source"
      action = [{
        name             = "Source"
        category         = "Source"
        owner            = "AWS"
        provider         = "CodeStarSourceConnection"
        version          = "1"
        output_artifacts = ["source_output"]
        configuration = {
          ConnectionArn    = module.github_connection.arn # future terraform-aws-codeconnections
          FullRepositoryId = "my-org/my-repo"
          BranchName       = "main"
        }
      }]
    },
    {
      name = "Deploy"
      action = [{
        name            = "Deploy"
        category        = "Deploy"
        owner           = "AWS"
        provider        = "CloudFormation"
        input_artifacts = ["source_output"]
        version         = "1"
        configuration = {
          ActionMode   = "REPLACE_ON_FAILURE"
          Capabilities = "CAPABILITY_IAM"
          StackName    = "casey-minimal-stack"
          TemplatePath = "source_output::template.yaml"
        }
      }]
    }
  ]
}
```
</details>

<details>
<summary><b>2 · CodeStarSourceConnection (GitHub via CodeConnections) — explicit DetectChanges</b></summary>

```hcl
stages = [
  {
    name = "Source"
    action = [{
      name             = "Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["source_output"]
      configuration = {
        ConnectionArn    = module.github_connection.arn
        FullRepositoryId = "FinancialPartnerscasey/casey-app"
        BranchName       = "main"
        DetectChanges    = "true" # free-form config key; not validated by the provider — see Architecture Notes
      }
    }]
  },
  { name = "Build", action = [{ name = "Build", category = "Build", owner = "AWS", provider = "CodeBuild", version = "1", input_artifacts = ["source_output"], configuration = { ProjectName = "casey-app-build" } }] }
]
```
</details>

<details>
<summary><b>3 · Legacy webhook (aws_codepipeline_webhook, GITHUB_HMAC)</b></summary>

```hcl
module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"

  name                       = "casey-legacy-github"
  role_arn                   = module.pipeline_role.arn
  artifact_store_bucket_name = module.artifact_bucket.name
  kms_key_arn                = module.artifact_kms.arn

  stages = [
    { name = "Source", action = [{ name = "Source", category = "Source", owner = "ThirdParty", provider = "GitHub", version = "1", output_artifacts = ["source_output"], configuration = { Owner = "my-org", Repo = "my-repo", Branch = "main" } }] },
    { name = "Build", action = [{ name = "Build", category = "Build", owner = "AWS", provider = "CodeBuild", version = "1", input_artifacts = ["source_output"], configuration = { ProjectName = "casey-app-build" } }] }
  ]

  webhooks = {
    github = {
      authentication = "GITHUB_HMAC"
      target_action  = "Source"
      filter = [
        { json_path = "$.ref", match_equals = "refs/heads/{Branch}" }
      ]
    }
  }
}

# secret_token isolated in its own sensitive variable, keyed the same as webhooks
module "pipeline_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"
  #... (same module call) — shown separately here only to highlight the field:
  webhook_secret_tokens = {
    github = var.github_webhook_secret # from a secure input, never hardcoded
  }
}
```
</details>

<details>
<summary><b>4 · CodeStar Notifications rule wiring an SNS topic</b></summary>

```hcl
module "pipeline_alerts_topic" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-sns?ref=v1.0.0"
  name   = "casey-app-pipeline-alerts"
  # the topic's own policy must allow codestar-notifications.amazonaws.com to sns:Publish
}

module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"
  #... name / role_arn / artifact_store_bucket_name / kms_key_arn / stages...

  notification_rules = {
    execution_state = {
      event_type_ids = [
        "codepipeline-pipeline-pipeline-execution-failed",
        "codepipeline-pipeline-pipeline-execution-succeeded",
      ]
      targets = [{ address = module.pipeline_alerts_topic.arn }]
    }
  }
}
```
</details>

<details>
<summary><b>5 · V2 pipeline with trigger + pipeline_variables blocks</b></summary>

```hcl
module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"

  name                       = "casey-v2-app"
  pipeline_type              = "V2"
  role_arn                   = module.pipeline_role.arn
  artifact_store_bucket_name = module.artifact_bucket.name
  kms_key_arn                = module.artifact_kms.arn

  stages = [
    { name = "Source", action = [{ name = "Source", category = "Source", owner = "AWS", provider = "CodeStarSourceConnection", version = "1", output_artifacts = ["source_output"], configuration = { ConnectionArn = module.github_connection.arn, FullRepositoryId = "my-org/my-repo", BranchName = "main" } }] },
    { name = "Deploy", action = [{ name = "Deploy", category = "Deploy", owner = "AWS", provider = "CloudFormation", input_artifacts = ["source_output"], version = "1", configuration = { ActionMode = "REPLACE_ON_FAILURE", Capabilities = "CAPABILITY_IAM", StackName = "#{variables.Environment}-casey-app", TemplatePath = "source_output::template.yaml" } }] }
  ]

  triggers = {
    Source = {
      push = { branches = { includes = ["main"] } }
    }
  }

  pipeline_variables = {
    Environment = { default_value = "staging", description = "Target deploy environment" }
  }
}
```
</details>

<details>
<summary><b>6 · Multi-stage — source → build → manual approval → deploy</b></summary>

```hcl
stages = [
  { name = "Source", action = [{ name = "Source", category = "Source", owner = "AWS", provider = "CodeStarSourceConnection", version = "1", output_artifacts = ["source_output"], configuration = { ConnectionArn = module.github_connection.arn, FullRepositoryId = "my-org/my-repo", BranchName = "main" } }] },
  { name = "Build", action = [{ name = "Build", category = "Build", owner = "AWS", provider = "CodeBuild", version = "1", input_artifacts = ["source_output"], output_artifacts = ["build_output"], configuration = { ProjectName = "casey-app-build" } }] },
  { name = "Approval", action = [{ name = "ManualApproval", category = "Approval", owner = "AWS", provider = "Manual", version = "1" }] },
  { name = "Deploy", action = [{ name = "Deploy", category = "Deploy", owner = "AWS", provider = "CloudFormation", input_artifacts = ["build_output"], version = "1", configuration = { ActionMode = "REPLACE_ON_FAILURE", Capabilities = "CAPABILITY_IAM", StackName = "casey-app", TemplatePath = "build_output::template.yaml" } }] }
]
```
</details>

<details>
<summary><b>7 · Cross-region artifact stores — primary Region + us-west-2</b></summary>

```hcl
module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"

  name     = "casey-cross-region"
  role_arn = module.pipeline_role.arn

  artifact_store_bucket_name = module.artifact_bucket_primary.name # home Region — no region field
  kms_key_arn                = module.artifact_kms_primary.arn

  cross_region_artifact_stores = {
    "us-west-2" = {
      bucket_name = module.artifact_bucket_usw2.name # regional terraform-aws-s3-bucket call
      kms_key_arn = module.artifact_kms_usw2.arn     # regional terraform-aws-kms CMK
    }
  }

  stages = [
    { name = "Source", action = [{ name = "Source", category = "Source", owner = "AWS", provider = "CodeStarSourceConnection", version = "1", output_artifacts = ["source_output"], configuration = { ConnectionArn = module.github_connection.arn, FullRepositoryId = "my-org/my-repo", BranchName = "main" } }] },
    { name = "DeployUSW2", action = [{ name = "Deploy", category = "Deploy", owner = "AWS", provider = "CloudFormation", input_artifacts = ["source_output"], version = "1", region = "us-west-2", configuration = { ActionMode = "REPLACE_ON_FAILURE", Capabilities = "CAPABILITY_IAM", StackName = "casey-app-usw2", TemplatePath = "source_output::template.yaml" } }] }
  ]
}
```
</details>

<details>
<summary><b>8 · Tags — merge with provider <code>default_tags</code></b></summary>

```hcl
# Caller's provider block owns default_tags; the module never sets it.
provider "aws" {
  default_tags {
    tags = { Owner = "platform", ManagedBy = "terraform" }
  }
}

module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"
  #... name / role_arn / artifact_store_bucket_name / kms_key_arn / stages...

  tags = {
    Environment = "prod" # resource tag — wins over default_tags on key conflict
    App         = "lending-portal"
  }
}
# module.pipeline.tags_all == { Owner, ManagedBy, Environment, App }
```
</details>

<details>
<summary><b>9 · Secure-by-default opt-out — BASIC notification detail (NOT artifact encryption, which has no opt-out)</b></summary>

```hcl
module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"
  #... name / role_arn / artifact_store_bucket_name / kms_key_arn / stages...

  notification_rules = {
    execution_state = {
      detail_type    = "BASIC" # opt-out of the "FULL" secure-baseline default — lower-volume, summary-only
      event_type_ids = ["codepipeline-pipeline-pipeline-execution-failed"]
      targets        = [{ address = module.pipeline_alerts_topic.arn }]
    }
  }

  # webhooks and notification_rules are both optional collections — omitting either
  # (leave as {}) is itself a valid, secure default: no legacy webhook surface, no
  # notification fan-out. Artifact-store encryption has NO such opt-out — kms_key_arn
  # remains required regardless.
}
```
</details>

<details>
<summary><b>10 · <code>for_each</code> pattern — multiple webhooks + multiple notification rules</b></summary>

```hcl
module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"
  #... name / role_arn / artifact_store_bucket_name / kms_key_arn / stages...

  webhooks = {
    github_primary = {
      authentication = "GITHUB_HMAC"
      target_action  = "Source"
      filter         = [{ json_path = "$.ref", match_equals = "refs/heads/main" }]
    }
    github_release = {
      authentication = "GITHUB_HMAC"
      target_action  = "Source"
      filter         = [{ json_path = "$.ref", match_equals = "refs/tags/v*" }]
    }
  }
  webhook_secret_tokens = {
    github_primary = var.github_webhook_secret_primary
    github_release = var.github_webhook_secret_release
  }

  notification_rules = {
    failures = {
      event_type_ids = ["codepipeline-pipeline-pipeline-execution-failed"]
      targets        = [{ address = module.pagerduty_topic.arn }]
    }
    all_state_changes = {
      event_type_ids = ["codepipeline-pipeline-pipeline-execution-started", "codepipeline-pipeline-pipeline-execution-succeeded", "codepipeline-pipeline-pipeline-execution-failed"]
      targets        = [{ address = module.slack_topic.arn }]
      detail_type    = "BASIC"
    }
  }
}
```
</details>

<details>
<summary><b>11 · Conditional stage execution — before_entry / on_success / on_failure + retry</b></summary>

```hcl
stages = [
  { name = "Source", action = [{ name = "Source", category = "Source", owner = "AWS", provider = "CodeStarSourceConnection", version = "1", output_artifacts = ["source_output"], configuration = { ConnectionArn = module.github_connection.arn, FullRepositoryId = "my-org/my-repo", BranchName = "main" } }] },
  {
    name   = "Deploy"
    action = [{ name = "Deploy", category = "Deploy", owner = "AWS", provider = "CloudFormation", input_artifacts = ["source_output"], version = "1", configuration = { ActionMode = "REPLACE_ON_FAILURE", Capabilities = "CAPABILITY_IAM", StackName = "casey-app", TemplatePath = "source_output::template.yaml" } }]

    on_failure = {
      result = "ROLLBACK"
      retry_configuration = {
        retry_mode = "ALL_ACTIONS"
      }
    }
  }
]
```
</details>

<details>
<summary><b>12 · Parallel actions with <code>run_order</code></b></summary>

```hcl
stages = [
  { name = "Source", action = [{ name = "Source", category = "Source", owner = "AWS", provider = "CodeStarSourceConnection", version = "1", output_artifacts = ["source_output"], configuration = { ConnectionArn = module.github_connection.arn, FullRepositoryId = "my-org/my-repo", BranchName = "main" } }] },
  {
    name = "ParallelTests"
    action = [
      { name = "UnitTests", category = "Test", owner = "AWS", provider = "CodeBuild", version = "1", input_artifacts = ["source_output"], run_order = 1, configuration = { ProjectName = "casey-app-unit-tests" } },
      { name = "LintCheck", category = "Test", owner = "AWS", provider = "CodeBuild", version = "1", input_artifacts = ["source_output"], run_order = 1, configuration = { ProjectName = "casey-app-lint" } },
    ]
  }
]
```
</details>

<details>
<summary><b>13 · <code>import</code> block — adopt an existing pipeline</b></summary>

```hcl
import {
  to = module.pipeline.aws_codepipeline.this
  id = "casey-app-existing"
}

# aws_codepipeline_webhook and aws_codestarnotifications_notification_rule both
# import by their ARN — their id AND arn are the same string (see Architecture Notes).
import {
  to = module.pipeline.aws_codepipeline_webhook.this["github"]
  id = "arn:aws:codepipeline:us-east-1:123456789012:webhook:github-webhook-name"
}
```
</details>

<details>
<summary><b>14 · End-to-end composition — IAM role + S3 bucket + KMS + SNS + CodePipeline (finale)</b></summary>

```hcl
# Foundation: service role, trusted by codepipeline.amazonaws.com
module "pipeline_role" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-iam-role?ref=v1.0.0"
  name   = "casey-app-pipeline"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "codepipeline.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
  inline_policies = {
    pipeline-execution = {
      policy = data.aws_iam_policy_document.pipeline_execution.json # s3/kms/codebuild/cloudformation actions — see Required IAM Permissions
    }
  }
}

# Foundation: customer-managed CMK for artifact encryption
module "artifact_kms" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-kms?ref=v1.0.0"
  alias  = "casey/app-pipeline-artifacts"
}

# Foundation: artifact bucket
module "artifact_bucket" {
  source      = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"
  name        = "casey-app-pipeline-artifacts"
  kms_key_arn = module.artifact_kms.arn
}

# Foundation: notification topic
module "pipeline_alerts_topic" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-sns?ref=v1.0.0"
  name   = "casey-app-pipeline-alerts"
}

# This module — the pipeline itself
module "pipeline" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-codepipeline?ref=v1.0.0"

  name     = "casey-app"
  role_arn = module.pipeline_role.arn

  artifact_store_bucket_name = module.artifact_bucket.name
  kms_key_arn                = module.artifact_kms.arn

  stages = [
    { name = "Source", action = [{ name = "Source", category = "Source", owner = "AWS", provider = "CodeStarSourceConnection", version = "1", output_artifacts = ["source_output"], configuration = { ConnectionArn = module.github_connection.arn, FullRepositoryId = "FinancialPartnerscasey/casey-app", BranchName = "main" } }] },
    { name = "Build", action = [{ name = "Build", category = "Build", owner = "AWS", provider = "CodeBuild", version = "1", input_artifacts = ["source_output"], output_artifacts = ["build_output"], configuration = { ProjectName = "casey-app-build" } }] },
    { name = "Deploy", action = [{ name = "Deploy", category = "Deploy", owner = "AWS", provider = "CloudFormation", input_artifacts = ["build_output"], version = "1", configuration = { ActionMode = "REPLACE_ON_FAILURE", Capabilities = "CAPABILITY_IAM", StackName = "casey-app", TemplatePath = "build_output::template.yaml" } }] }
  ]

  notification_rules = {
    execution_state = {
      event_type_ids = ["codepipeline-pipeline-pipeline-execution-failed", "codepipeline-pipeline-pipeline-execution-succeeded"]
      targets        = [{ address = module.pipeline_alerts_topic.arn }]
    }
  }

  tags = { Environment = "prod", App = "lending-portal" }
}
```
</details>

---

## 📥 Inputs

- **Core:** `name` (FORCE-NEW), `role_arn`, `artifact_store_bucket_name`, `kms_key_arn`, `stages`
- **Pipeline configuration:** `pipeline_type` (`V1` | `V2`, default `V1`), `execution_mode` (`SUPERSEDED` | `QUEUED` | `PARALLEL`, default `SUPERSEDED`)
- **Artifact store:** `artifact_store_type` (closed to `"S3"`), `artifact_store_encryption_key_type` (closed to `"KMS"`), `cross_region_artifact_stores` (`map(object({ bucket_name, kms_key_arn }))`, default `{}`)
- **V2-only:** `triggers` (`map(object(...))`, default `{}`), `pipeline_variables` (`map(object({ default_value?, description? }))`, default `{}`)
- **Webhooks:** `webhooks` (`map(object(...))`, default `{}`), `webhook_secret_tokens` (`map(string)`, `sensitive`, default `{}`)
- **Notifications:** `notification_rules` (`map(object(...))`, default `{}`)
- **Universal:** `tags` (default `{}`)

---

## 🧾 Outputs

- **Primary:** `id`, `arn`, `name`
- **Pipeline attributes:** `trigger_all` (empty list on V1 pipelines)
- **Webhooks:** `webhook_arns`, `webhook_urls` (maps keyed by the caller's `webhooks` key)
- **Notifications:** `notification_rule_arns` (map keyed by the caller's `notification_rules` key)
- **Tags:** `tags_all`

> ℹ️ No output is marked `sensitive` — the one secret-bearing input (`webhook_secret_tokens`) is never read back into any output.

---

## 🧠 Architecture Notes

- **ARN / ID formats:**
 - Pipeline `id` == `name`; `arn` → `arn:aws:codepipeline:<region>:<account>:<name>`.
 - `aws_codepipeline_webhook`'s `id` **AND** `arn` are both the webhook ARN — there is no separate short id.
 - `aws_codestarnotifications_notification_rule`'s `id` **AND** `arn` are also both the rule ARN — same pattern.
- **`stage`/`action` are ordered nested blocks, not a keyed collection.** `var.stages` is `list(object(...))` rendered with `dynamic "stage"`/`dynamic "action"`, preserving list order — reordering the list reorders the pipeline graph. There is no natural stable key here the way there is for VPC subnets; list order **is** the semantic key.
- **Force-new / immutable fields:** `name` (AWS CodePipeline does not support renaming via `UpdatePipeline`). `role_arn`, `artifact_store_bucket_name`, `kms_key_arn`, and `stages` are all updatable in place.
- **Minimum two stages, first stage Source-only.** Enforced here via `validation {}` blocks on `var.stages` — the provider does not catch either constraint until `CreatePipeline`.
- **`artifact_store_bucket_name` is the S3 bucket NAME, not the ARN** — a common copy-paste mistake when wiring from `terraform-aws-s3-bucket`, whose *primary* output is `arn`. Use the bucket's `name` output instead.
- **Only `S3` / `KMS` are valid today.** `artifact_store_type` and `artifact_store_encryption_key_type` are effectively constants, closed via `validation {}` rather than hardcoded, so a future AWS-added value is a variable-value change, not a module change.
- **Symmetric KMS keys only.** An asymmetric CMK's ARN fails at pipeline **execution** time (artifact encrypt/decrypt), not at `terraform apply` — the provider schema cannot catch this.
- **`DetectChanges` configuration key.** For `CodeStarSourceConnection` source actions, the `configuration` map's `DetectChanges` key (default `true`) controls whether CodePipeline auto-starts on new commits — a free-form map entry this module cannot validate.
- **Cross-region pipelines need one `artifact_store` per Region.** The primary store never sets `region`; each `cross_region_artifact_stores` entry does.
- **`tags` vs `tags_all`.** `var.tags` flows to every taggable resource in the composite; `tags_all` is the computed merge over provider `default_tags` (resource tags win). `default_tags` is the caller's provider-block concern, never set here.
- **Destroy ordering.** Deleting a pipeline does not delete its artifact bucket contents, its service role, its KMS key, or any resource an action deployed (CodeBuild projects, CloudFormation stacks, ECS services) — those are owned by sibling modules/resources and must be cleaned up independently.
- **No `us-east-1` constraint.** CodePipeline is a regional service like the others in this library — no global-resource gotcha applies here.

---

## 🧱 Design Principles

| Hardened default | Behavior | Opt-out / control |
|---|---|---|
| **Artifact store encryption** | Customer-managed KMS key **required** — `kms_key_arn` has no default; `encryption_key` always rendered | **No opt-out** for the primary store — this is a hard invariant, not a toggle |
| **Least-privilege IAM** | Module never creates or widens the service role's policy; `iam:PassRole` documented as the caller-identity minimum | **No opt-out** — hard invariant |
| **Webhook secrets** | `secret_token` isolated in its own `sensitive = true` variable, never nested in a non-sensitive output-producing map | none — secret-bearing inputs are always isolated |
| **Notification detail** | `detail_type` defaults to `"FULL"` (richer audit trail) | set `detail_type = "BASIC"` per rule for lower-volume, summary-only notifications |
| **Cross-account / cross-region key sharing** | Documented requirement that the CMK's key policy grant the service role — not enforced by this module | caller manages the CMK key policy in `terraform-aws-kms` |

Other principles: the pipeline's service role, artifact bucket, and KMS CMK are deliberately excluded from this module (each is a distinct blast radius owned by a purpose-built sibling module); webhooks/notification rules/cross-region stores/triggers/pipeline variables are all `for_each`-over-map child collections keyed by a stable caller-chosen string, while stages/actions are the one genuinely ordered collection in this module.

---

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
terraform plan # requires valid AWS credentials (profile / SSO / OIDC) + a region
terraform apply
terraform output
```

> ⚠️ `plan` / `apply` require valid AWS credentials and a configured region (provider block / `AWS_PROFILE` / SSO / OIDC). Always pin the module source with `?ref=v1.0.0`, never a branch.

---

## 🧪 Testing

- `terraform init -backend=false && terraform validate` — schema + reference integrity.
- `terraform fmt -check` — formatting.
- `terraform plan` against a sandbox account — confirm the artifact store always renders an `encryption_key` block and that `stages` produces at least two `stage` blocks with the first Source-only.
- Confirm `iam:PassRole` is scoped correctly by attempting `apply` with an identity that lacks it — expect `AccessDenied` on `role_arn`, not a silent success.
- If `webhooks` is set, confirm `webhook_urls` is non-empty and register the URL with the third-party provider; if `notification_rules` is set, confirm a test pipeline execution produces a notification at the target.
- Destroy test in a throwaway account — confirm the artifact bucket, service role, and KMS key all survive (owned by sibling modules).

---

## 💬 Example Output

```text
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.

Outputs:

arn = "arn:aws:codepipeline:us-east-1:123456789012:casey-app"
id = "casey-app"
name = "casey-app"
notification_rule_arns = {
 "execution_state" = "arn:aws:codestar-notifications:us-east-1:123456789012:notificationrule/2cdc68a3-8f7c-4893-b6a5-45b362bd4f2b"
}
tags_all = { "Environment" = "prod", "App" = "lending-portal" }
trigger_all = []
webhook_arns = {}
webhook_urls = {}
```

---

## 🔍 Troubleshooting

- **`AccessDenied` / `InvalidStructureException` on `role_arn` at apply:** The Terraform identity is missing `iam:PassRole` on that specific ARN (or an `iam:PassedToService` condition mismatch). This is the #1 CodePipeline authoring failure — see the `iam:PassRole` callout in Required IAM Permissions.
- **Pipeline created but every action fails at execution time:** The **service role's own policy** is missing a permission for an action type used in `stages` — this module never grants those; see the Transitive-permissions gotcha table and union the statements the actions actually use.
- **`CreatePipeline` rejects the config with a structural error about the first stage:** The first stage must contain only `Source`-category actions, and there must be at least two stages — both enforced here via `validation {}`, but double-check `stages[0].action[*].category`.
- **Artifact encrypt/decrypt fails only at pipeline run time, not at `apply`:** `kms_key_arn` points at an **asymmetric** CMK. CodePipeline only supports symmetric keys; the provider schema cannot catch this at plan time.
- **`trigger` / `variable` block rejected:** `pipeline_type` is still `"V1"`. Set `pipeline_type = "V2"` — caught here by validation before it reaches AWS, but confirm the variable is actually wired.
- **Tag drift from `default_tags` overlap:** `tags_all` merges resource tags over provider `default_tags`, resource tags winning. If a tag value differs from what you set in `var.tags`, a `default_tags` entry is colliding — set the value explicitly in `var.tags`.
- **Credential-chain failures (`NoCredentialProviders` / `ExpiredToken`):** No valid credentials resolved. Set `AWS_PROFILE`, refresh SSO, or confirm OIDC role assumption in CI — the module never takes credentials as variables.
- **Webhook or notification rule import fails with "resource not found":** Both `aws_codepipeline_webhook` and `aws_codestarnotifications_notification_rule` import by **ARN** (their `id` is the same ARN) — a bare name will not resolve.
- **`DependencyViolation`-style destroy issues:** Deleting the pipeline does not touch the artifact bucket, service role, or KMS key — if a downstream action created its own resources (a CloudFormation stack, an ECS service), those must be torn down independently; this module has no visibility into them.

---

## 🔗 Related Docs

- Terraform Registry — `hashicorp/aws` provider: `aws_codepipeline`, `aws_codepipeline_webhook`, `aws_codestarnotifications_notification_rule`
- AWS — *CodePipeline pipeline structure reference* (stage/action/condition/rule schema)
- AWS — *CodePipeline quotas* (pipelines, webhooks, custom actions, naming constraints, per-Region availability)
- AWS — *CodePipeline data protection* / *S3 artifact encryption* (symmetric-KMS-only constraint)
- AWS — *CodePipeline action reference* (per-action-type service-role permission requirements)
- AWS — *CodeStar Notifications concepts* (event type id reference for `notification_rules[*].event_type_ids`)
- — `terraform-aws-iam-role`, `terraform-aws-s3-bucket`, `terraform-aws-kms`, `terraform-aws-sns` (sibling modules)

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
