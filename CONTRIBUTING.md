# Contributing

Thanks for helping improve **IAC_OpenTofu**! This repo is a library of small,
copy-and-run [OpenTofu](https://opentofu.org/) templates for homelab and
small-business operators. The bar for a contribution is simple: a newcomer
should be able to clone the repo, copy your template, fill in values, and
deploy without external help.

## Standard template layout

Every template lives in its own directory under `templates/` and contains
**exactly** these six files:

| File                       | Purpose                                                                 |
| -------------------------- | ----------------------------------------------------------------------- |
| `providers.tf`             | `terraform {}` block (`required_version` + pinned `required_providers`) and the `provider "..." {}` config block. |
| `variables.tf`             | All input variables, each with `description`, `type`, a safe `default`, and a `validation {}` block where it prevents a foot-gun. |
| `main.tf`                  | The resources the template provisions.                                  |
| `outputs.tf`               | Useful outputs (IDs, IPs, MACs, interface names). Sensitive outputs marked `sensitive = true`. |
| `terraform.tfvars.example` | A working example using **fake placeholders only** (see below).         |
| `README.md`                | What it provisions, prerequisites, the values to set, and how to run it. |

Reusable modules live under `modules/<name>/` and consuming examples under
`examples/<name>/`.

## Rules

1. **Pin provider versions with `~>`.** Check the
   [OpenTofu registry](https://search.opentofu.org/) for the current stable
   version *before* you pin, and use `source` **and** `version` in every
   `required_providers` block. Set `required_version = ">= 1.9.0"`.

2. **Never commit secrets or state.** Credentials are `variable`s that default
   to `null` and are supplied via environment variables (the provider reads the
   matching env var when the argument is `null`). Mark every secret variable
   `sensitive = true`. The `.gitignore` already blocks `*.tfvars`, `*.tfstate*`,
   `*.pem`, and `*.key` — keep it that way.

3. **Fake placeholders only** in `terraform.tfvars.example` and the README.
   Use hostnames like `pve.example.com` / `router.example.com`, IPs from the
   documentation ranges `192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24`,
   the literal `CHANGE_ME`, and obviously-fake tokens/keys. Nothing that could
   be mistaken for a real secret.

4. **Comment for a newcomer.** Every config section should say what it does and
   what the user is expected to change.

5. **Validate before you open a PR.** From the repo root:

   ```bash
   tofu fmt -recursive          # canonical formatting (2-space indent, aligned =)
   cd templates/<your-template>
   tofu init                    # download providers
   tofu validate                # check against the real provider schemas
   ```

   Resource type names and argument names must be **exact** — do not invent
   arguments. When in doubt, read the provider docs on the registry.

## Opening a pull request

1. Fork the repo and create a feature branch.
2. Add your template following the layout and rules above.
3. Add a row for your template to the **Available templates** table in the
   top-level `README.md`.
4. Run `tofu fmt -recursive` and `tofu validate` and confirm both pass.
5. Open a PR describing what the template provisions and which provider/version
   it targets.

Keep PRs focused — one template (or one fix) per PR is easiest to review.
