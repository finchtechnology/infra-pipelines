# live/azure/sandbox

The Azure stack: a virtual network from `azure/network` and a storage account from `azure/secure-storage` that only the `data` subnet can reach (service endpoint and storage firewall), both pinned to release tags of the module library.

Pull requests that change this folder get the checks (fmt, validate, tflint, Checkov) but no plan: the sandbox's GitHub identity can't be granted roles. Plan and apply locally:

```bash
az login
export ARM_SUBSCRIPTION_ID="$(az account show --query id --output tsv)"
cd live/azure/sandbox
terraform init
terraform plan -var="resource_group_name=<the sandbox resource group>"
```

State is local and cleared for each new sandbox.
