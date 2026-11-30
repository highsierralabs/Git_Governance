#!/bin/sh
# git-governance audit 1.0: read-only state of every git repository in a workspace.
# USAGE:  audit.sh [<workspace-dir>]     default: the folder that holds this repository
# OUTPUT: one line per repository, then one indented line per finding. ASCII only.
#         Exit 0 always: this reports, it does not gate.
# Never fetches, stages, writes or commits. Ahead and behind counts are measured
# against the last fetch, so a remote that moved since then is not seen.

root=${1:-$(cd "$(dirname "$0")/../.." && pwd)}
noreply='^[0-9]+\+[A-Za-z0-9-]+@users\.noreply\.github\.com$'
repos=0
flagged=0

for d in "$root"/*/; do
  d=${d%/}
  [ -e "$d/.git" ] || continue
  repos=$((repos + 1))
  name=$(basename "$d")
  branch=$(git -C "$d" rev-parse --abbrev-ref HEAD 2>/dev/null)
  findings=

  note() { findings="$findings    - $1
"; }

  if [ -z "$(git -C "$d" remote)" ]; then
    note "no remote: no copy outside this machine"
  elif ! git -C "$d" rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
    note "branch $branch has no upstream"
  else
    ahead=$(git -C "$d" rev-list --count '@{u}..HEAD')
    behind=$(git -C "$d" rev-list --count 'HEAD..@{u}')
    [ "$ahead" -gt 0 ] && note "$ahead unpushed commit(s)"
    [ "$behind" -gt 0 ] && note "$behind commit(s) behind upstream"
  fi

  dirty=$(git -C "$d" status --porcelain | wc -l | tr -d ' ')
  [ "$dirty" -gt 0 ] && note "$dirty uncommitted path(s) (rule 13)"

  email=$(git -C "$d" config --local --get user.email)
  if [ -z "$email" ]; then
    note "no repo-local identity (rule 1)"
  elif ! printf '%s\n' "$email" | grep -Eq "$noreply"; then
    note "identity is not a GitHub noreply address with its numeric id (rule 1)"
  fi

  if ! git -C "$d" ls-files --error-unmatch .gitattributes >/dev/null 2>&1; then
    note "no tracked .gitattributes; core.autocrlf here is '$(git -C "$d" config --get core.autocrlf)' (rule 10)"
  fi

  hooks=$(git -C "$d" config --get core.hooksPath)
  kit=none
  if [ -z "$hooks" ]; then
    note "no hooks active (core.hooksPath unset)"
  elif [ -f "$d/$hooks/check-commit-msg.sh" ]; then
    kit=$(sed -n 's/^# git-governance kit \([0-9.]*\):.*/\1/p' "$d/$hooks/check-commit-msg.sh" | sed -n 1p)
    adopted=$(sed -n 's/^adopted=//p' "$d/$hooks/governance.conf" 2>/dev/null | tr -d '\r' | sed -n 1p)
    if [ "$hooks" = kit/githooks ]; then
      : # the kit's own repository runs the template settings; there is no adoption point
    elif [ -n "$adopted" ]; then
      range="$adopted..HEAD"
      [ "$adopted" = root ] && range=HEAD   # adopted before its first commit: check them all
      bad=$( (cd "$d" && sh "$hooks/check-commit-msg.sh" --range "$range" 2>/dev/null) | cut -d: -f1 | sort -u | wc -l | tr -d ' ')
      [ "$bad" -gt 0 ] && note "$bad commit(s) since adoption that the hook would refuse"
    else
      note "kit present but governance.conf has no adopted= commit"
    fi
  else
    kit=own
  fi

  profile=no
  for p in docs/GOVERNANCE.md GOVERNANCE.md; do
    [ -f "$d/$p" ] && profile=yes
  done
  [ "$profile" = no ] && note "no governance profile"

  printf '%-40s branch=%-20s hooks=%-5s profile=%s\n' "$name" "$branch" "$kit" "$profile"
  if [ -n "$findings" ]; then
    flagged=$((flagged + 1))
    printf '%s' "$findings"
  fi
done

echo
echo "audit: $repos repositories, $flagged with findings (not fetched; see header)"
