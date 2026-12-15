# infra-pipelines

Reusable GitHub Actions workflows that plan Terraform on every pull request and apply after approval, signing in to the cloud with OIDC instead of stored keys. They deploy modules from [terraform-modules-aws-azure](https://github.com/finchtechnology/terraform-modules-aws-azure); the write-up is on our site: [Modules and pipelines](https://finchtechsolutions.com/modules-and-pipelines).

## Problem

> "Changes go straight into the console with no review, and nobody can see what a change will do before it happens."

When changes are made by hand, or applied from someone's laptop with long-lived keys, there is no record of who changed what, no chance to review it first, and a leaked key opens the whole account.

## Architecture

```mermaid
flowchart LR
    lib[Module library<br/>tagged releases] --> live[live/ stacks<br/>pin module tags]
    live --> pr[Pull request]
    pr -->|OIDC, read-only plan role| plan[fmt, validate, tflint,<br/>Checkov, AWS plan]
    plan -->|sticky comment| pr
    pr -->|merge| main[main]
    main -->|sandbox environment:<br/>reviewer approves| apply[terraform apply]
    apply -->|OIDC, scoped apply role| aws[AWS]
    plan -.->|Azure: checks pass| local[Local plan and apply<br/>az login]
    local --> azure[Azure]
```

## What it does

The same module library and the same checks cover both clouds. What differs is how far the pipeline can go in each cloud's sandbox.

| | AWS | Azure |
| --- | --- | --- |
| Stack | [`live/aws/sandbox`](live/aws/sandbox): a VPC from `aws/network` and an artifacts bucket from `aws/secure-bucket` | [`live/azure/sandbox`](live/azure/sandbox): a VNet from `azure/network` and a storage account from `azure/secure-storage` that only the VNet's `data` subnet can reach (service endpoint plus storage firewall, no public endpoint, Entra ID access only) |
| Module pins | `aws-network-v1.0.0`, `aws-secure-bucket-v1.0.0` | `azure-network-v1.0.0`, `azure-secure-storage-v1.0.0` |
| Checks on every pull request | fmt, validate, tflint, Checkov (`plan-aws`) | fmt, validate, tflint, Checkov (`plan-azure`) |
| Plan | In CI, as a sticky pull request comment, with the read-only plan role | Locally with `az login` |
| Apply | On merge to `main`, after approval in the `sandbox` environment (`apply-aws`) | Locally with `az login` |
| Sign-in | OIDC to an IAM role (plan role for pull requests, apply role for `main`) | OIDC to managed identities with federated credentials; in the sandbox they can't be granted roles, so CI stops at the checks |
| State | S3 bucket (`TF_STATE_BUCKET`), lock file in S3 | Local, cleared with each sandbox |

The workflows:

- `terraform-plan` (reusable): checks a stack (fmt, validate, tflint, Checkov). For AWS, while a sandbox is live, it also runs `terraform plan` with the read-only plan role and posts it on the pull request as one comment that is updated on every push, with account IDs and GUIDs redacted because this repo is public. For Azure it runs the checks only.
- `plan-aws` and `plan-azure`: call `terraform-plan` for their stack on pull requests that touch it.
- `terraform-apply` (reusable, AWS): applies a stack from `main` behind a GitHub environment whose required reviewer approves each run, signing in with the apply role over OIDC. It applies the plan it saved, one apply per stack at a time, and skips with a notice when no sandbox is live.
- `apply-aws`: calls `terraform-apply` for `live/aws/sandbox` when a change to it reaches `main`. Run it from the Actions tab to apply `main` again in a new sandbox.
- `oidc-smoke`: run by hand on `main` to check that this repo can sign in to the current AWS sandbox with the apply role.

## Key decisions

1. **OIDC, no stored keys, in both clouds.** Every run gets short-lived credentials from GitHub's OIDC token: an IAM role on AWS, a managed identity with federated credentials on Azure. There is no cloud secret in the repo to leak or rotate. The trust setup for each cloud is in [docs/oidc-setup.md](docs/oidc-setup.md).
2. **Separate plan and apply identities.** Any branch with an open pull request can sign in as the read-only plan identity, so it can't change anything. Only `main` and the `sandbox` environment (deployment branches limited to `main`) can use the apply identity, and its permissions are scoped to what the stacks deploy.
3. **A person approves every apply.** `terraform-apply` runs in a GitHub environment with a required reviewer, and applies exactly the saved plan it made, not a fresh one.
4. **Stacks pin module versions.** Both `live/` stacks pull each module by its release tag (`aws-network-v1.0.0`, `azure-network-v1.0.0`), so an upgrade is a reviewed pull request with its own plan.
5. **Azure runs locally in the sandbox, not by design.** The Azure sandbox lets GitHub sign in as a managed identity but doesn't allow granting it any role, so a CI plan or apply would be refused. Azure CI therefore stops at the checks, and plans and applies run locally from the same `live/` code. In a subscription where roles can be assigned, the Azure stack plugs into the same plan and apply workflows as AWS.

## How to run it

Each cloud has its own 4-hour sandbox, and one is live at a time.

**AWS.** The workflows need, in the AWS account:

- An IAM OIDC provider for GitHub, a read-only plan role trusted by pull requests, and an apply role trusted by `main` and the `sandbox` environment ([docs/oidc-setup.md](docs/oidc-setup.md) has the trust policies).
- An S3 bucket for Terraform state, with a random suffix in its name.

and these repository variables: `AWS_PLAN_ROLE_ARN`, `AWS_ROLE_ARN`, `TF_STATE_BUCKET` (the state bucket's name) and `SANDBOX_EXPIRES` (when the account goes away, as a UTC time). Cloud jobs skip with a note once `SANDBOX_EXPIRES` has passed or while `TF_STATE_BUCKET` is unset, so checks stay green between sessions. In our sandboxes a private setup step creates all of this at the start of each session.

Then open a pull request that changes `live/aws/sandbox` and the plan appears as a comment. Merging it runs `apply-aws`, which waits for approval in the `sandbox` environment (Settings > Environments: a required reviewer, deployment branches `main` only) and then applies. `oidc-smoke`, run from the Actions tab on `main`, checks the apply role on its own.

**Azure.** Start a sandbox, then plan and apply from your machine:

```bash
az login
export ARM_SUBSCRIPTION_ID="$(az account show --query id --output tsv)"
cd live/azure/sandbox
terraform init
terraform plan -var="resource_group_name=<the sandbox resource group>"
terraform apply -var="resource_group_name=<the sandbox resource group>"
```

The stack deploys into the resource group the sandbox provides and never creates one. Pull requests that change `live/azure/sandbox` still get the checks in CI.

### Calling the workflows from another repository

Both reusable workflows are self-contained, so another repository can call them at the `v1` tag:

```yaml
permissions:
  contents: read
  id-token: write
  pull-requests: write

jobs:
  plan:
    uses: finchtechnology/infra-pipelines/.github/workflows/terraform-plan.yml@v1
    with:
      stack: live/aws/sandbox
      cloud: aws
```

For an Azure stack, pass `cloud: azure`: the caller gets the same checks (fmt, validate, tflint, Checkov), and plans and applies run locally as above, since the sandbox's GitHub identity can't be granted roles.

The calling repository needs the same repo variables, its own OIDC trust in the cloud (see [docs/oidc-setup.md](docs/oidc-setup.md)) and, for `terraform-apply`, its own `sandbox` environment. tflint uses the caller's `.tflint.hcl` when it has one at the repo root, and a built-in config with the AWS and azurerm rulesets otherwise.

## Cost and teardown

Nothing here costs money on its own. The AWS stack is a VPC without NAT gateways, flow logs to CloudWatch and one bucket; the Azure stack is a VNet without a NAT gateway and one LRS storage account. Each sandbox is deleted at the end of its session, so there is nothing to tear down. Outside a sandbox, run `terraform destroy` in the stack: with the same backend settings on AWS, and from the machine that holds the local state on Azure.

## Status

Reference implementation, built in a sandbox. Plan on pull request and approved apply on merge have both run end to end in an AWS sandbox; the Azure stack passes the same checks in CI and has been planned and applied locally in an Azure sandbox. The workflows are tagged `v1`.

---

Built in a sandbox. Want this in your environment? Finch delivers it as a fixed-scope project. [finchtechsolutions.com](https://finchtechsolutions.com)
