# live/aws/sandbox

The AWS stack this repo plans on every pull request: a VPC from `aws/network` and an artifacts bucket from `aws/secure-bucket` (named with a random suffix: account IDs never go in resource names), both pinned to release tags of the module library. No budget, because the sandbox has no Budgets.

Run it locally with the sandbox credentials:

```bash
cd live/aws/sandbox
terraform init -backend-config="bucket=$(aws ssm get-parameter --name /sandbox/tfstate-bucket --query Parameter.Value --output text)"
terraform plan
```

Pull requests that change this folder (or the plan workflow) get the plan as a comment while a sandbox is live. Merging one runs `apply-aws`, which waits for approval in the `sandbox` environment and then applies the same plan it shows.
