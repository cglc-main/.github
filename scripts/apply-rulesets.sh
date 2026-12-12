#!/usr/bin/env bash
# Apply the rulesets in rulesets/ to the repositories of the organization (rulesets/README.md).
#
# For each repository in rulesets/repos.json and each ruleset it lists: build the wanted ruleset (the repository's
# required status checks go into `main`), read the one on GitHub with the same name and target, print the diff,
# then, once confirmed, PUT it (or POST it when the repository does not have it yet). A ruleset that already matches
# is left alone, so running the script twice changes nothing.
#
#   scripts/apply-rulesets.sh                 every repository, asks before each change
#   scripts/apply-rulesets.sh infra auth      only these repositories
#   scripts/apply-rulesets.sh --ruleset main  only this ruleset (repeatable; names as in repos.json)
#   scripts/apply-rulesets.sh --dry-run       print the diffs, change nothing
#   scripts/apply-rulesets.sh --yes           do not ask
#
# Needs gh (signed in as an organization owner), jq and diff. Run by the owner: it changes GitHub settings.
set -euo pipefail

ORG=${ORG:-cglc-main}
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SPEC="$ROOT/rulesets"

dry_run=false
assume_yes=false
repos=()
only=()
while [ $# -gt 0 ]; do
  arg=$1
  shift
  case "$arg" in
    --ruleset)
      [ $# -gt 0 ] || {
        echo "--ruleset needs a name" >&2
        exit 2
      }
      only+=("$1")
      shift
      ;;
    --dry-run) dry_run=true ;;
    --yes | -y) assume_yes=true ;;
    -h | --help)
      sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    -*)
      echo "unknown option: $arg" >&2
      exit 2
      ;;
    *) repos+=("$arg") ;;
  esac
done

for tool in gh jq diff; do
  command -v "$tool" >/dev/null || {
    echo "$tool is required" >&2
    exit 1
  }
done

if [ ${#repos[@]} -eq 0 ]; then
  mapfile -t repos < <(jq -r 'keys_unsorted[]' "$SPEC/repos.json")
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The fields a ruleset is compared on, in a stable order: what GitHub returns has ids, links and timestamps too,
# and lists rules and bypass actors in its own order.
normalize() {
  jq -S '{name, target, enforcement, conditions, bypass_actors, rules}
    | .bypass_actors |= sort_by(.actor_type, (.actor_id // 0))
    | .rules |= (map(
        if .type == "required_status_checks"
        then .parameters.required_status_checks |= sort_by(.context, (.integration_id // 0))
        else . end) | sort_by(.type))'
}

# The wanted ruleset <name> for <repo>.
wanted() {
  local repo=$1 name=$2
  if [ "$name" = main ]; then
    jq --argjson checks "$(jq --arg r "$repo" '.[$r].required_status_checks' "$SPEC/repos.json")" '
      if ($checks | length) > 0 then
        .rules += [{
          type: "required_status_checks",
          parameters: {
            strict_required_status_checks_policy: false,
            do_not_enforce_on_create: false,
            required_status_checks: ($checks | map({context: .}))
          }
        }]
      else . end' "$SPEC/main.json"
  else
    cat "$SPEC/$name.json"
  fi
}

confirm() {
  $assume_yes && return 0
  local answer
  read -r -p "$1 [y/N] " answer </dev/tty
  [ "$answer" = y ] || [ "$answer" = Y ]
}

changed=0
for repo in "${repos[@]}"; do
  if ! jq -e --arg r "$repo" 'has($r)' "$SPEC/repos.json" >/dev/null; then
    echo "$repo is not in rulesets/repos.json" >&2
    exit 1
  fi
  mapfile -t names < <(jq -r --arg r "$repo" '.[$r].rulesets[]' "$SPEC/repos.json")
  # The repository's own rulesets (not the organization's).
  gh api "repos/$ORG/$repo/rulesets?includes_parents=false" >"$tmp/list.json"

  for name in "${names[@]}"; do
    if [ ${#only[@]} -gt 0 ] && ! printf '%s\n' "${only[@]}" | grep -qxF -- "$name"; then
      continue
    fi
    wanted "$repo" "$name" >"$tmp/wanted.json"
    rs_name=$(jq -r .name "$tmp/wanted.json")
    rs_target=$(jq -r .target "$tmp/wanted.json")
    id=$(jq -r --arg n "$rs_name" --arg t "$rs_target" \
      '[.[] | select(.name == $n and .target == $t)] | if length > 1 then error("more than one") else (.[0].id // "") end' \
      "$tmp/list.json")

    if [ -n "$id" ]; then
      gh api "repos/$ORG/$repo/rulesets/$id" | normalize >"$tmp/current.json"
    else
      echo '{}' >"$tmp/current.json"
    fi
    normalize <"$tmp/wanted.json" >"$tmp/next.json"

    label="$ORG/$repo: $rs_target ruleset \"$rs_name\"${id:+ (id $id)}"
    if diff -q "$tmp/current.json" "$tmp/next.json" >/dev/null; then
      echo "= $label: up to date"
      continue
    fi
    changed=$((changed + 1))
    echo "~ $label:"
    diff -u --label current --label wanted "$tmp/current.json" "$tmp/next.json" || true

    $dry_run && continue
    if ! confirm "Apply to $label?"; then
      echo "  skipped"
      continue
    fi
    if [ -n "$id" ]; then
      gh api -X PUT "repos/$ORG/$repo/rulesets/$id" --input "$tmp/wanted.json" >/dev/null
    else
      id=$(gh api -X POST "repos/$ORG/$repo/rulesets" --input "$tmp/wanted.json" --jq .id)
    fi
    echo "  applied (id $id)"
  done
done

if $dry_run; then
  echo "$changed ruleset(s) differ; nothing was changed (--dry-run)."
fi
