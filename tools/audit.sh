#!/bin/sh
# git-governance audit 1.1: read-only state of every git repository in a workspace.
# USAGE:  audit.sh [<workspace-dir>]     default: the folder that holds this repository
# OUTPUT: one line per repository, then one indented line per finding. ASCII only.
#         Exit 0 always: this reports, it does not gate.
# Never fetches, stages, writes or commits. Ahead and behind counts are measured
# against the last fetch, so a remote that moved since then is not seen.
# A linked worktree is not a repository: it is listed under the repository it belongs
# to, with the local branches not merged into the one checked out (parallel work 11).

root=${1:-$(cd "$(dirname "$0")/../.." && pwd)}
rootp=$(cd "$root" && pwd -P)
noreply='^[0-9]+\+[A-Za-z0-9-]+@users\.noreply\.github\.com$'
repos=0
flagged=0
linked=0
nl='
'

for d in "$root"/*/; do
  d=${d%/}
  [ -e "$d/.git" ] || continue
  name=$(basename "$d")
  branch=$(git -C "$d" rev-parse --abbrev-ref HEAD 2>/dev/null)

  # A folder whose git dir is not the common dir is a linked worktree of another tree.
  gitdir=$(cd "$d" && cd "$(git rev-parse --git-dir 2>/dev/null)" 2>/dev/null && pwd -P)
  common=$(cd "$d" && cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P)
  if [ -n "$gitdir" ] && [ "$gitdir" != "$common" ]; then
    primary=$(git -C "$d" worktree list --porcelain | sed -n '1s/^worktree //p')
    if [ "$(cd "$primary/.." 2>/dev/null && pwd -P)" = "$rootp" ]; then
      linked=$((linked + 1))    # its repository is in this folder and lists it
      continue
    fi
    printf '%-40s branch=%-20s linked worktree of %s\n' "$name" "$branch" "$primary"
    dirty=$(git -C "$d" status --porcelain | wc -l | tr -d ' ')
    [ "$dirty" -gt 0 ] && printf '    - %s uncommitted path(s) (rule 13)\n' "$dirty"
    continue
  fi

  repos=$((repos + 1))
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

  top=$(git -C "$d" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')
  wts=$(git -C "$d" worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p' | sed 1d)
  oldifs=$IFS
  IFS=$nl
  for w in $wts; do
    IFS=$oldifs
    case "$w" in
      "$top"/*) show=${w#"$top"/} ;;
      *)        show=$w ;;
    esac
    if [ ! -d "$w" ]; then
      note "linked worktree registered at $show, but the folder is gone (parallel work 11)"
      continue
    fi
    wbranch=$(git -C "$w" rev-parse --abbrev-ref HEAD 2>/dev/null)
    wdirty=$(git -C "$w" status --porcelain | wc -l | tr -d ' ')
    if [ "$wdirty" -gt 0 ]; then
      note "linked worktree $show on $wbranch, $wdirty uncommitted path(s) (parallel work 11)"
    else
      note "linked worktree $show on $wbranch (parallel work 11)"
    fi
  done
  IFS=$oldifs

  unmerged=$(git -C "$d" branch --no-merged HEAD --format='%(refname:short)' 2>/dev/null)
  if [ -n "$unmerged" ]; then
    count=$(printf '%s\n' "$unmerged" | wc -l | tr -d ' ')
    note "$count local branch(es) not merged into $branch: $(printf '%s\n' "$unmerged" | tr '\n' ' ' | sed 's/ $//')"
  fi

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
[ "$linked" -gt 0 ] && echo "audit: $linked folder(s) here are linked worktrees, listed under their repositories"
exit 0
