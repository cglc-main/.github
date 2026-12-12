# Contributing to cglc-main

How to change anything in the organization's repositories. The documentation of everything is
[cglc-main/docs](https://github.com/cglc-main/docs); how a change reaches production is
[delivery.md](https://github.com/cglc-main/docs/blob/main/delivery.md).

## Branches and pull requests

- Every change goes to `main` through a pull request. Nobody pushes to `main`, and `main` is never force-pushed or
  deleted (the repository's ruleset; [rulesets](https://github.com/cglc-main/.github/tree/main/rulesets)).
- Work on a branch of your own, named after what it does: `fix/login-redirect`, `feat/grafana-viewer`. One topic per
  pull request; split a big feature into a stack of small ones (`gh stack`).
- A pull request merges once its required checks pass and a code owner (`.github/CODEOWNERS`) has approved it after
  its last push. A new push dismisses the approval. Merges are squashed.
- In `infra`, merging is deploying: Flux applies `main` to production within minutes.

## Pull request title: Conventional Commits

The title becomes the commit on `main` (squash merges), and the `pr-title` check rejects one that is not a
[Conventional Commit](https://www.conventionalcommits.org/):

```
<type>(<optional scope>): <what changes, lower case, imperative>
```

| Type | When | Release of an app |
|---|---|---|
| `feat` | a new capability | minor |
| `fix`, `perf` | a bug fix, a speed-up | patch |
| `feat!` / `fix!`, or `BREAKING CHANGE:` in the body | breaks something that relies on it | major |
| `docs`, `chore`, `ci`, `build`, `test`, `refactor`, `style`, `revert` | everything else | none |

Examples: `feat(ui): show the user's groups`, `fix: keep the session after a password change`,
`ci: run e2e on every push`.

## Documentation in the same change

A change that changes how something works updates [cglc-main/docs](https://github.com/cglc-main/docs) in the same
change: open the docs pull request together with the code one and link them to each other. A pull request whose docs
are missing is not finished.

## Secrets

- Never commit a secret in the clear: no tokens, passwords, keys, kubeconfigs or `.env` files, not even in a branch
  that is deleted later (its history stays on GitHub). Secret scanning with push protection blocks the obvious ones,
  not all of them.
- Secrets are encrypted with SOPS, and only the owner can encrypt and decrypt them. When your change needs a new or
  changed secret, put a placeholder in the pull request (for example `REPLACE_ME` in the manifest, never the real
  value) and say in its description which secret, in which file, and what it is for. The owner sets the value.
- Hand a value to the owner directly, never in an issue, a pull request, a commit or a workflow log.
- GitHub Actions secrets live in environments and are changed by the owner only.
- If you have committed or pasted a secret by mistake, tell the owner at once: it has to be rotated, deleting it is
  not enough.

## Asking for a review

1. Open the pull request when it is ready, or as a draft while it is not. Fill in the template's checklist.
2. Make the checks pass. A failing check is yours to fix; ask in the pull request if you are stuck.
3. Mark it ready for review: the code owner is requested automatically. Say in the description what you checked and
   what you could not (for `infra`, attach what `tofu plan` showed).
4. Answer every comment with a change or a reply. Each push after an approval needs a new one.
5. The owner merges, or approves and you merge.
