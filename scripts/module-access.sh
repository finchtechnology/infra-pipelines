#!/usr/bin/env bash
# Lets git (and so `terraform init`) clone the private module library in CI. With a deploy key in
# MODULES_DEPLOY_KEY, rewrites the library's https URL to ssh and signs in with the key, so module
# sources stay https. Without one, it does nothing: that is the setup once the library is public.
set -euo pipefail

if [ -z "${MODULES_DEPLOY_KEY:-}" ]; then
  echo "No MODULES_DEPLOY_KEY; cloning the module library over https without credentials."
  exit 0
fi

mkdir -p ~/.ssh
chmod 700 ~/.ssh
printf '%s\n' "$MODULES_DEPLOY_KEY" > ~/.ssh/modules_deploy_key
chmod 600 ~/.ssh/modules_deploy_key

# GitHub's published SSH host key (docs.github.com, "GitHub's SSH key fingerprints").
echo "github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl" >> ~/.ssh/known_hosts

git config --global core.sshCommand "ssh -i ~/.ssh/modules_deploy_key -o IdentitiesOnly=yes"
git config --global \
  url."git@github.com:finchtechnology/terraform-modules-aws-azure.git".insteadOf \
  "https://github.com/finchtechnology/terraform-modules-aws-azure.git"

echo "Module library: cloning over ssh with the deploy key."
