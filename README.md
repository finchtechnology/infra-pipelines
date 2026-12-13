# infra-pipelines

Reusable GitHub Actions workflows that plan Terraform on every pull request and apply after approval, signing in to the cloud with OIDC instead of stored keys.

> Work in progress: the plan and apply workflows are being built. This README is filled in as they land.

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

- `oidc-smoke`: run by hand on `main` to check that this repo can sign in to the current AWS sandbox over OIDC with the apply role
- Planned: a reusable plan workflow with a plan comment, a reusable apply workflow behind an environment approval, and `live/` stacks that use the module library

## Key decisions

1. **OIDC, no stored keys.** Short-lived credentials per run.
2. **Separate plan and apply roles.** Pull requests get a read-only role; only `main` can assume the apply role.
3. **Cloud jobs only while a sandbox is live.** The `SANDBOX_EXPIRES` repo variable holds the sandbox's end time, and cloud jobs skip once it has passed, so checks stay green between sessions with nothing to turn off.

## How to run it

Start a sandbox and run the bootstrap, which sets this repo's `AWS_ROLE_ARN`, `AWS_PLAN_ROLE_ARN` and `SANDBOX_EXPIRES` variables (4 hours from the bootstrap, or `--expires 2h30m` for the time left). Then run `oidc-smoke` from the Actions tab on `main`.

## Cost and teardown

Nothing here costs money on its own. The sandbox is deleted at the end of each session.

## Status

Reference implementation, built in a sandbox.

---

Built in a sandbox. Want this in your environment? Finch delivers it as a fixed-scope project. [finchtechsolutions.com](https://finchtechsolutions.com)
