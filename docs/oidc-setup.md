# OIDC setup

How the workflows in this repo sign in to AWS and Azure without stored keys, and what each identity is allowed to do. In our sandboxes the roles and identities are created at the start of each session; this page describes what they are so you can build the same thing in your own account or subscription.

## How it works

Every workflow run can ask GitHub for a short-lived OpenID Connect token. The token's `sub` (subject) claim says which repository and which trigger the run came from. The cloud trusts GitHub's token issuer (`https://token.actions.githubusercontent.com`) and hands out temporary credentials only when the subject matches a rule you wrote.

```mermaid
flowchart LR
    run[Workflow run] -->|request token| gh[GitHub OIDC issuer]
    gh -->|signed token, sub claim| run
    run -->|AssumeRoleWithWebIdentity| sts[AWS STS]
    sts -->|checks aud and sub| role{Which role?}
    role -->|pull_request| plan[Plan role<br/>read-only]
    role -->|main or sandbox environment| apply[Apply role<br/>scoped write]
```

## Subjects

The subject starts with the repository's subject prefix. The repositories here use GitHub's immutable form, which carries the owner and repository IDs, so renaming or recreating a repository can't take over its trust:

```
repo:<owner>@<owner-id>/<repo>@<repo-id>
```

Check a repository's prefix with:

```bash
gh api repos/<owner>/<repo>/actions/oidc/customization/sub --jq .sub_claim_prefix
```

The rest of the subject depends on the trigger:

| Run | Subject | Role |
| --- | --- | --- |
| Pull request (any branch) | `<prefix>:pull_request` | Plan |
| Push or manual run on `main` | `<prefix>:ref:refs/heads/main` | Apply |
| Job that names a GitHub environment | `<prefix>:environment:<name>` | Apply, for `sandbox` only |

The last row is easy to miss: once a job sets `environment:`, its subject names the environment and no longer the branch. `terraform-apply.yml` runs in the `sandbox` environment, so the apply role trusts `<prefix>:environment:sandbox`, and the environment's deployment branches are limited to `main` in the repository settings.

## AWS

One IAM OIDC identity provider per account, for `token.actions.githubusercontent.com` with audience `sts.amazonaws.com`. Two roles trust it.

**Plan role.** Trusts only the `pull_request` subject. Any branch with an open pull request presents that subject, including workflow changes nobody has reviewed yet, so this role is read-only: `ReadOnlyAccess`, plus write access to the state lock files (`*.tflock`) and nothing else. It can run `terraform plan` but never change a resource or the state.

**Apply role.** Trusts `main` and the `sandbox` environment. It has no broad managed policy. Instead each project adds the permissions it deploys with, scoped by naming convention where AWS allows it:

- EC2 networking (VPCs, subnets, route tables, gateways, flow logs) and CloudWatch log groups.
- IAM roles whose names contain `flow-logs`, for the flow log delivery role.
- S3 buckets whose names start with `finch-`, and their objects.
- The state bucket and its objects.

The trust policy, with placeholders:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Principal": {
        "Federated": "arn:aws:iam::<account-id>:oidc-provider/token.actions.githubusercontent.com"
      },
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": [
            "repo:<owner>@<owner-id>/infra-pipelines@<repo-id>:ref:refs/heads/main",
            "repo:<owner>@<owner-id>/infra-pipelines@<repo-id>:environment:sandbox"
          ]
        }
      }
    }
  ]
}
```

The plan role's trust is the same with one subject, `...:pull_request`.

The workflows sign in with `aws-actions/configure-aws-credentials`, reading the role ARN from a repository variable (`AWS_PLAN_ROLE_ARN` or `AWS_ROLE_ARN`) and masking the account ID in the logs. The job needs `permissions: id-token: write`.

## Azure

Azure uses a user-assigned managed identity with federated credentials. Unlike AWS, a federated credential matches one subject exactly, with no wildcards, so each branch, environment and the `pull_request` trigger is its own credential:

| Identity | Federated credentials |
| --- | --- |
| Plan | `<prefix>:pull_request` |
| Apply | `<prefix>:ref:refs/heads/main` (add `<prefix>:environment:<name>` for a job that runs in an environment) |

Each credential uses issuer `https://token.actions.githubusercontent.com` and audience `api://AzureADTokenExchange`, and Azure refuses two credentials with the same subject on one identity. Workflows sign in with `azure/login` using the identity's client ID (`AZURE_PLAN_CLIENT_ID` or `AZURE_CLIENT_ID`), the tenant ID and the subscription ID. Outside the sandbox, give the plan identity `Reader` and the apply identity `Contributor`, both scoped to the one resource group the stack deploys into.

**Sandbox limit.** In the Azure sandbox the identities and their federated credentials can be created, and GitHub can sign in as them, but no role can be assigned to them. A signed-in workflow can't read or change anything, so in this repo Azure CI runs the checks only (fmt, validate, tflint, Checkov) and Azure plans and applies run locally with `az login`. In a subscription where you can assign roles, the same identities work with the AWS-style flow: plan on pull request, apply behind the environment.

## Checking it

- `oidc-smoke`: run it by hand on `main` to check the apply role in the current AWS sandbox.
- A pull request that changes `live/aws/sandbox` signs in with the plan role and posts the plan.
- `apply-aws` from the Actions tab signs in with the apply role from the `sandbox` environment after approval.

If a run fails with `Not authorized to perform sts:AssumeRoleWithWebIdentity`, the role doesn't trust the subject the run presented. Compare the trigger with the table above, and check that the role was created after the repository and environment were added to its trust.
