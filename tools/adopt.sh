#!/bin/sh
# git-governance adopt 1.0: set a repository up to follow the baseline.
# USAGE:  adopt.sh <repo-dir> [--publishes] [--bytes] [--attribution]
#                  [--id-regex <ere>] [--identity-from <other-repo-dir>]
#           --publishes        a push publishes (a public repository): pre-push scans the tree
#           --bytes            byte-faithful line endings ('* -text') instead of LF
#           --attribution      AI attribution trailers are allowed
#           --id-regex <ere>   subjects must match this extended regular expression
#           --identity-from    copy the repo-local name and email of another repository
# OUTPUT: one "adopt:" line per thing done or found, then the commands that finish the
#         job. Exit 0 when set up, 1 when refused (nothing is written), 2 on bad usage.
# <repo-dir> may be a repository, or a folder that is not one yet (it is initialised
# on main). Writes .gitattributes, .githooks/ and docs/GOVERNANCE.md where they are
# missing, and the local settings user.name, user.email and core.hooksPath.
# Never stages, commits or pushes (baseline rule 4): those stay with a person or agent.

gov=$(cd "$(dirname "$0")/.." && pwd)
kit="$gov/kit/githooks"
noreply='^[0-9]+\+[A-Za-z0-9-]+@users\.noreply\.github\.com$'

say()   { echo "adopt: $1"; }
die()   { echo "adopt: REFUSED: $1 Nothing was changed." >&2; exit 1; }
usage() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

target=
publishes=false
endings=lf
attribution=off
idre=
idfrom=
while [ $# -gt 0 ]; do
  case "$1" in
    --publishes)     publishes=true ;;
    --bytes)         endings=bytes ;;
    --attribution)   attribution=on ;;
    --id-regex)      [ $# -ge 2 ] || usage; shift; idre=$1 ;;
    --identity-from) [ $# -ge 2 ] || usage; shift; idfrom=$1 ;;
    -*)              usage ;;
    *)               [ -z "$target" ] || usage; target=$1 ;;
  esac
  shift
done
[ -n "$target" ] || usage

# ---- checks first: nothing is written until all of them pass ----
[ -d "$kit" ] || die "the kit is missing at $kit."
[ -d "$target" ] || die "$target is not a folder."
if [ -n "$idfrom" ]; then
  [ -d "$idfrom" ] || die "--identity-from $idfrom is not a folder."
  idfrom=$(cd "$idfrom" && pwd)
  from_name=$(git -C "$idfrom" config --local --get user.name)
  from_email=$(git -C "$idfrom" config --local --get user.email)
  [ -n "$from_email" ] || die "$idfrom has no repo-local user.email to copy."
fi
cd "$target" || exit 1

isrepo=no
if [ -e .git ]; then
  isrepo=yes
elif git rev-parse --git-dir >/dev/null 2>&1; then
  die "$target is a folder inside another repository."
fi

email=
[ "$isrepo" = yes ] && email=$(git config --local --get user.email)
if [ -z "$email" ] && [ -z "$idfrom" ]; then
  die "there is no repo-local identity (rule 1). Rerun with --identity-from <a repository that has one>."
fi

ownhooks=
if [ "$isrepo" = yes ]; then
  ownhooks=$(git config --local --get core.hooksPath)
  [ "$ownhooks" = .githooks ] && ownhooks=
fi
if [ -z "$ownhooks" ] && [ -e .githooks ]; then
  die "$target already has a .githooks folder; it looks adopted already."
fi

# ---- writes ----
if [ "$isrepo" = no ]; then
  git init -q -b main . || exit 1
  say "initialised a new repository on main"
fi

if [ -z "$email" ]; then
  git config user.name "$from_name"
  git config user.email "$from_email"
  email=$from_email
  say "identity copied from $(basename "$idfrom")"
fi
if ! printf '%s\n' "$email" | grep -Eq "$noreply"; then
  say "NOTE: the identity is not a GitHub noreply address with its numeric id (rule 1)"
fi

if [ -f .gitattributes ]; then
  say ".gitattributes is already there and was left alone; check it states the policy (rule 10)"
  endings_text='As `.gitattributes` states'
elif [ "$endings" = bytes ]; then
  printf '%s\n' '# Bytes in, bytes out: no line-ending conversion anywhere.' '* -text' > .gitattributes
  say "wrote .gitattributes: byte-faithful"
  endings_text='Byte-faithful (`* -text`)'
else
  printf '%s\n' '# Keep LF in the working tree on every checkout, whatever core.autocrlf says.' '* text=auto eol=lf' > .gitattributes
  say "wrote .gitattributes: LF-normalized"
  endings_text='LF-normalized (`* text=auto eol=lf`)'
fi

if adopted=$(git rev-parse -q --verify HEAD 2>/dev/null); then
  hascommits=yes
else
  hascommits=no
  adopted=root
fi

if [ -n "$ownhooks" ]; then
  say "core.hooksPath is $ownhooks: the repository keeps its own hooks, and adopts by its profile"
else
  mkdir .githooks || exit 1
  for f in "$kit"/*; do
    [ "$(basename "$f")" = governance.conf ] || cp "$f" .githooks/
  done
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      id_regex=*)    printf '%s\n' "id_regex=$idre" ;;
      attribution=*) printf '%s\n' "attribution=$attribution" ;;
      publishes=*)   printf '%s\n' "publishes=$publishes" ;;
      adopted=*)     printf '%s\n' "adopted=$adopted" ;;
      *)             printf '%s\n' "$line" ;;
    esac
  done < "$kit/governance.conf" > .githooks/governance.conf
  git config core.hooksPath .githooks
  say "copied the hook kit to .githooks/ and switched it on (publishes=$publishes, attribution=$attribution, adopted=$adopted)"
fi

profile=
for p in docs/GOVERNANCE.md GOVERNANCE.md; do
  [ -f "$p" ] && profile=$p
done
if [ -n "$profile" ]; then
  say "$profile is already there and was left alone"
else
  mkdir -p docs
  if [ "$attribution" = on ]; then a=On; else a=Off; fi
  if [ "$publishes" = true ]; then pub=Yes; else pub=No; fi
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '| Attribution |'*)      printf '%s\n' "| Attribution | $a |" ;;
      '| Line endings |'*)     printf '%s\n' "| Line endings | $endings_text |" ;;
      '| A push publishes |'*) printf '%s\n' "| A push publishes | $pub |" ;;
      *)                       printf '%s\n' "$line" ;;
    esac
  done < "$gov/PROFILE_TEMPLATE.md" > docs/GOVERNANCE.md
  profile=docs/GOVERNANCE.md
  say "wrote $profile from the template: fill in the empty rows before committing"
fi

if [ "$publishes" = true ] && [ "$hascommits" = yes ]; then
  if out=$(sh "$kit/public-safety.sh" HEAD 2>&1); then
    say "public-safety scan of HEAD: clean"
  else
    say "public-safety scan of HEAD found things to settle before the next push:"
    printf '%s\n' "$out" | sed 's/^/    /'
  fi
fi

dirty=$(git status --porcelain | grep -v -e '^?? \.githooks/' -e '^?? \.gitattributes$' -e '^?? docs/' | wc -l | tr -d ' ')
[ "$dirty" -gt 0 ] && say "NOTE: $dirty other uncommitted path(s) were already here; classify them first (rule 13)"

echo
echo "Left for you (this script never stages or commits):"
echo "  1. Fill in the empty rows of $profile."
if [ -z "$ownhooks" ]; then
  echo "  2. git add .gitattributes .githooks $profile"
  echo "     git update-index --chmod=+x .githooks/commit-msg .githooks/pre-push .githooks/check-commit-msg.sh .githooks/public-safety.sh"
else
  echo "  2. git add .gitattributes $profile"
fi
echo "  3. Commit, with a subject of 72 characters or fewer."
if [ -z "$(git remote)" ]; then
  echo "  4. Add a remote and push when the owner asks: there is no copy outside this machine yet."
fi
exit 0
