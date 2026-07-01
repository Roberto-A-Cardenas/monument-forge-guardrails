# monument-forge-guardrails

A minimal, working demo that proves automated cost and security gates on
Terraform pull requests. Every PR against `main` runs two independent checks
in parallel via GitHub Actions: [Checkov](https://www.checkov.io/) scans the
Terraform for security misconfigurations, and [Infracost](https://www.infracost.io/)
estimates the monthly cost and blocks the PR if it exceeds a budget policy.
Both are wired up as required status checks, so a PR that introduces an
insecure or too-expensive change cannot be merged until it's fixed.

This was validated end-to-end on a real AWS sandbox account and a real GitHub
PR ([#1](https://github.com/Roberto-A-Cardenas/monument-forge-guardrails/pull/1)):
a commit that widened S3 access and resized the RDS instance to Multi-AZ
`db.m5.xlarge` made both checks fail (Checkov flagged 8 S3 findings, Infracost
flagged $524.36/month against the $250/month policy); a follow-up commit on
the same PR reverted both changes and both checks passed.

## What's in `main`

`main` holds the compliant baseline: a private, versioned S3 bucket and a
single-AZ `db.t4g.micro` RDS instance (~$14/month). The Terraform also
provisions a minimal VPC with two subnets, a security group, and a DB
parameter group - these exist only because this AWS sandbox has no default
VPC, and RDS Multi-AZ needs subnets in two AZs even when Multi-AZ is off.

## Checkov: what it checks and how to change it

Checkov runs against `terraform/` using [`.checkov.yaml`](.checkov.yaml) and
its own [GitHub Action](https://github.com/bridgecrewio/checkov-action). On
the compliant baseline it's 38/38 checks passed. Seven checks are explicitly
skipped in `.checkov.yaml`, each with a one-line reason in a comment - they
require infrastructure genuinely out of scope for a minimal demo (a KMS CMK
for Performance Insights, an IAM role for enhanced monitoring, a second
bucket for access logging or cross-region replication, a CloudWatch Log
Group for VPC flow logs, an SNS/Lambda destination for S3 event
notifications) or directly conflict with the demo's own workflow (deletion
protection would block the `terraform destroy` right after recording a
walkthrough; Multi-AZ is off in the baseline to keep the demo cheap).

To add a check: remove it from the `skip-check` list (or don't add it in the
first place - the default ruleset covers 800+ checks). To skip a check: add
its ID under `skip-check` in [`.checkov.yaml`](.checkov.yaml) with a comment
explaining why, following the existing pattern.

## Infracost: how the $250/month budget is configured

The budget threshold lives entirely in one file:
[`policies/infracost-policy.rego`](policies/infracost-policy.rego), a
[Rego](https://www.openpolicyagent.org/docs/latest/policy-language/) policy
evaluated by `infracost comment --policy-path`. To change the threshold, edit
the `maxMonthlyCost` value in that file - nothing else needs to change.

```rego
deny[out] {
	maxMonthlyCost := 250.0
	...
}
```

[`.infracost/infracost.yml`](.infracost/infracost.yml) just points Infracost
at the `terraform/` directory. The GitHub Actions job
([`.github/workflows/infra-guardrails.yml`](.github/workflows/infra-guardrails.yml))
generates a cost breakdown of the PR's base branch, diffs it against the PR
branch, and posts the result as a PR comment while enforcing the Rego policy
- if the policy fails, `infracost comment` exits non-zero and the job fails.

Note: the `INFRACOST_API_KEY` used for this repo happens to be linked to an
Infracost Cloud org that has its own built-in cost guardrail also set at
$250/month. In the PR run, both mechanisms fired independently and agreed:
our Rego policy said "$524.36/month, over the $250.00/month budget policy"
and Infracost Cloud's own guardrail said "Cost increased by $510, threshold
was $250." The Rego policy is what actually fails the CI job here and is
the part you can read, version, and change in this repo without depending on
any Infracost Cloud account.

## Running it locally before opening a PR

```bash
# Terraform
cd terraform
terraform init
terraform validate
terraform plan   # read-only; never provisions anything

# Checkov (from repo root)
checkov -d terraform/ --config-file .checkov.yaml

# Infracost (from repo root, requires INFRACOST_API_KEY in the environment)
infracost breakdown --config-file .infracost/infracost.yml
```

## Prerequisites

- An AWS account/profile with credentials configured (only used for
  `terraform plan`/`validate` locally and by `infracost breakdown`, which
  reads pricing data - no resources are created by anything in this repo
  unless you explicitly run `terraform apply`).
- An [Infracost API key](https://www.infracost.io/docs/#quick-start) set as
  `INFRACOST_API_KEY` locally, and saved as a repository secret of the same
  name for the GitHub Actions workflow.
- `terraform`, `checkov`, and the `infracost` CLI installed locally if you
  want to run the checks before opening a PR.

## Branch protection

Required status checks are enforced by GitHub Actions naming the two jobs
`Checkov (security)` and `Infracost (cost)`, but requiring them on `main` is
a repository setting that has to be configured manually in GitHub:
**Settings > Branches > Add branch protection rule** for `main`, enable
**Require status checks to pass before merging**, and select `Checkov
(security)` and `Infracost (cost)` from the list (they'll only appear once
at least one PR has run them, which PR #1 in this repo already did).
