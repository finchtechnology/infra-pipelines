# infra-pipelines

Reusable GitHub Actions workflows that plan Terraform on every pull request and apply after approval, signing in to the cloud with OIDC instead of stored keys.

> Work in progress: plan on pull request and apply on merge are in place; the full write-up comes with the 1.0 release.

## Problem

> "Changes go straight into the console with no review, and nobody can see what a change will do before it happens."

## Architecture

```mermaid
flowchart LR
    pr[Pull request] -->|OIDC, read-only role| plan[terraform plan]
    plan -->|comment| pr
    merge[Merge to main] -->|environment approval| apply[terraform apply]
    apply -->|OIDC, scoped role| aws[AWS]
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

1. **OIDC, no stored keys.** Short-lived credentials per run.
2. **Separate plan and apply roles.** Pull requests get a read-only role; only `main` and the `sandbox` environment (deployment branches limited to `main`) can assume the apply role, and every apply waits for a reviewer.
3. **Cloud jobs only while a sandbox is live.** The `SANDBOX_EXPIRES` repo variable holds the sandbox's end time, and cloud jobs skip once it has passed, so checks stay green between sessions with nothing to turn off.

## How to run it

Start a sandbox and run the bootstrap, which sets this repo's `AWS_ROLE_ARN`, `AWS_PLAN_ROLE_ARN`, `TF_STATE_BUCKET` (the state bucket, sandboxctl 0.4.0 or later) and `SANDBOX_EXPIRES` variables (4 hours from the bootstrap, or `--expires 2h30m` for the time left). Then open a pull request that changes `live/aws/sandbox`: the plan appears as a comment. Merging it runs `apply-aws`, which waits for approval in the `sandbox` environment (Settings > Environments: `finchtechnology` as required reviewer, deployment branches `main` only) and then applies. `oidc-smoke` checks the apply role from the Actions tab on `main`.

While the module library is private, CI reads it with a read-only deploy key: add the public half as a deploy key on `terraform-modules-aws-azure` and the private half as the `MODULES_DEPLOY_KEY` secret here. `scripts/module-access.sh` rewrites the library's https URL to ssh, so module sources stay https and nothing changes when the library goes public.

## Cost and teardown

Nothing here costs money on its own. The applied stack is a VPC without NAT gateways, flow logs and one bucket, and the sandbox is deleted at the end of each session, so there is nothing to tear down. Outside a sandbox, run `terraform destroy` in the stack with the same backend settings.

## Status

Reference implementation, built in a sandbox.

---

Built in a sandbox. Want this in your environment? Finch delivers it as a fixed-scope project. [finchtechsolutions.com](https://finchtechsolutions.com)
