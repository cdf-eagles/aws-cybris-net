# GitHub settings

`scripts/configure-github.sh` applies the standard settings to one of the
account's repositories. It needs the GitHub command-line tool, `gh`, signed in as
an owner, and is safe to run again.

```sh
sh scripts/configure-github.sh aws-cybris-net --show    # print the current state only
sh scripts/configure-github.sh aws-cybris-net           # apply
```

## What it sets

| Area | Setting |
|---|---|
| Merges | Squash only; the branch is deleted on merge |
| `main` ruleset | Requires a pull request, signed commits, linear history, and the listed checks; forbids force-pushes and deletion |
| Legacy branch protection | Removed from the default branch, where it would apply unseen beside the ruleset |
| Secret scanning | On, with push protection; public repositories only |
| Dependabot | Alerts and security updates |
| Private vulnerability reporting | On; public repositories only |
| Actions | GitHub's own and the listed third-party ones only, each pinned to a full commit hash; the default token is read-only |

## Settings per repository

`scripts/github-settings/<repository>.conf` holds:

| Setting | Meaning |
|---|---|
| `allowed_actions` | Third-party actions allowed, separated by spaces |
| `required_checks` | Checks that the `main` ruleset requires, one per line; empty for none |
| `bypass_deploy_keys` | `true` lets the repository's deploy keys bypass the `main` ruleset |
| `release_tags` | `true` protects the release tags: only administrators create them, and nobody moves or deletes them |
| `release_tag_pattern` | The tags that `release_tags` protects, an fnmatch pattern under `refs/tags/`; `v*` when unset. `*` does not match a slash |
| `pages` | `workflow` publishes GitHub Pages from Actions workflows, from the default branch only; `false`, the default, leaves Pages alone |
