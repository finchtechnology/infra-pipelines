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
    pr -->|OIDC, read-only plan role| plan[fmt, validate, tflint,<br/>Checkov, terraform plan]
    plan -->|sticky comment| pr
    pr -->|merge| main[main]
    main -->|sandbox environment:<br/>reviewer approves| apply[terraform apply]
    apply -->|OIDC, scoped apply role| aws[AWS]
    live -.->|local plan and apply| azure[Azure]
```

## What it does

- `terraform-plan` (reusable): checks a stack (fmt, validate, tflint, Checkov) and, for AWS while a sandbox is live, runs `terraform plan` with the read-only plan role and posts it on the pull request as one comment that is updated on every push. When no sandbox is live, the comment says the plan was skipped.
- `plan-aws`: calls `terraform-plan` for [`live/aws/sandbox`](live/aws/sandbox) on pull requests that touch it.
- `live/aws/sandbox`: a VPC and an artifacts bucket from the module library, pinned to its release tags.
- `plan-azure` and [`live/azure/sandbox`](live/azure/sandbox): a virtual network and a storage account only its `data` subnet can reach. CI runs the checks; plans run locally, because the Azure sandbox's GitHub identity can't be granted roles.
- `oidc-smoke`: run by hand on `main` to check that this repo can sign in to the current AWS sandbox over OIDC with the apply role.
- `terraform-apply` (reusable): applies an AWS stack from `main` behind a GitHub environment whose required reviewer approves each run, signing in with the apply role over OIDC. Plans and applies the same saved plan; one apply per stack at a time; skips with a notice when no sandbox is live.
- `apply-aws`: calls `terraform-apply` for `live/aws/sandbox` when a change to it reaches `main`, behind the `sandbox` environment. Run it from the Actions tab to apply `main` again in a new sandbox.

## Key decisions

1. **OIDC, no stored keys.** Every run gets short-lived credentials from GitHub's OIDC token, so there is no cloud secret in the repo to leak or rotate. How the trust is set up, subject by subject, is in [docs/oidc-setup.md](docs/oidc-setup.md).
2. **Separate plan and apply roles.** Any branch with an open pull request can sign in as the read-only plan role, so it can't change anything. Only `main` and the `sandbox` environment (deployment branches limited to `main`) can assume the apply role, and its permissions are scoped to what the stacks deploy.
3. **A person approves every apply.** `terraform-apply` runs in a GitHub environment with a required reviewer, and applies exactly the saved plan it made, not a fresh one.
4. **Stacks pin module versions.** `live/` stacks pull each module by its release tag (`aws-network-v1.0.0`), so an upgrade is a reviewed pull request with its own plan.
5. **Cloud jobs only while a sandbox is live.** The `SANDBOX_EXPIRES` repo variable holds the sandbox's end time, and cloud jobs skip with a note once it has passed, so checks stay green between sessions with nothing to turn off. Plan comments redact account IDs and GUIDs, because this repo is public.

## How to run it

Start a sandbox and run the bootstrap, which sets this repo's `AWS_ROLE_ARN`, `AWS_PLAN_ROLE_ARN`, `TF_STATE_BUCKET` (the state bucket, sandboxctl 0.4.0 or later) and `SANDBOX_EXPIRES` variables (4 hours from the bootstrap, or `--expires 2h30m` for the time left). Then open a pull request that changes `live/aws/sandbox`: the plan appears as a comment. Merging it runs `apply-aws`, which waits for approval in the `sandbox` environment (Settings > Environments: `finchtechnology` as required reviewer, deployment branches `main` only) and then applies. `oidc-smoke` checks the apply role from the Actions tab on `main`.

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

The calling repository needs the same repo variables, its own OIDC trust in the cloud (see [docs/oidc-setup.md](docs/oidc-setup.md)) and, for `terraform-apply`, its own `sandbox` environment. tflint uses the caller's `.tflint.hcl` when it has one at the repo root, and a built-in config with the AWS and azurerm rulesets otherwise.

## Cost and teardown

Nothing here costs money on its own. The applied stack is a VPC without NAT gateways, flow logs and one bucket, and the sandbox is deleted at the end of each session, so there is nothing to tear down. Outside a sandbox, run `terraform destroy` in the stack with the same backend settings.

## Status

Reference implementation, built in a sandbox. Plan on pull request and approved apply on merge have both run end to end in an AWS sandbox; the Azure stack is planned and applied locally. The workflows are tagged `v1`.

---

Built in a sandbox. Want this in your environment? Finch delivers it as a fixed-scope project. [finchtechsolutions.com](https://finchtechsolutions.com)
