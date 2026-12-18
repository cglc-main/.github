# Rulesets

The rulesets of the organization's repositories, as code. `scripts/apply-rulesets.sh` applies them; the owner runs it
(it changes GitHub settings) and reads the diff it prints first. Change a ruleset here, through a pull request, then
apply it: a change made in GitHub's settings is overwritten by the next run.

| File | What |
|---|---|
| `repos.json` | Each repository: the checks its default branch requires and the rulesets it gets. |
| `main.json` | The default branch: no deletion, no force push, changes only through a pull request with one approval of a code owner (`.github/CODEOWNERS`, `* @bulbashenko`), given after the last push; squash merges only. The repository's checks from `repos.json` are added as `required_status_checks`. |
| `tags-create.json` | Release tags `v*`: only a release creates them (semantic-release in `.github/workflows/release.yml`, as cglc-auto-bot from the environment `bot`). |
| `tags-protect.json` | Release tags `v*` never move and are never deleted: Flux deploys an app from its tag. |
| `bot-branches.json` | The bot's branches, `renovate/**` (Renovate) and `revert/**` (`revert-pin` in infra): only cglc-auto-bot creates, pushes to and deletes them. The bot merges its own pull requests through its bypass of `main`, so a commit someone else pushed to its branch would reach `main` unreviewed. |

Bypass:

- **Organization owners**, on pull requests only for `main`: the owner merges their own pull requests, which nobody
  else can approve.
- **cglc-auto-bot** (GitHub App, id 5927813), on pull requests only: Renovate's pull requests and `revert-pin` in
  infra merge themselves without a person's approval.
- Only **cglc-auto-bot** (and organization owners) may create `v*` tags: the release workflow pushes them with the
  bot's token, whose key only jobs on `main` can read. `GITHUB_TOKEN` cannot, so a workflow pushed to another branch
  cannot cut a release. Apply `tags-create.json` only once every repository it covers releases through the bot
  (a caller of the old `release.yml` pushes tags with `GITHUB_TOKEN` and would fail).
- Only **cglc-auto-bot** and organization owners (always, not just on pull requests) may create, push to or delete
  `renovate/**` and `revert/**`. Renovate creates, rebases (force-pushes) and deletes its branches with the bot's token,
  `revert-pin` pushes its branch with it, and GitHub deletes a merged head branch as the one who merged it (the bot, or
  the owner for a major): all of these pass. Anyone else's push, "Update branch" included, is refused; to change a
  Renovate pull request, ask Renovate (the checkbox in it) or open your own pull request.

The script finds a ruleset by its name and target, so it creates new rulesets (tags, bot branches) the first time and updates them
afterwards. A ruleset it does not know (another name) is left alone.

```sh
scripts/apply-rulesets.sh --dry-run          # diffs only
scripts/apply-rulesets.sh                    # asks before each change
scripts/apply-rulesets.sh infra              # one repository
scripts/apply-rulesets.sh --ruleset main     # one ruleset, every repository
```
