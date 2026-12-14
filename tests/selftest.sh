#!/bin/sh
# git-governance self-test 1.3: the hook kit, adopt.sh and the audit's worktree report.
# USAGE:  sh tests/selftest.sh
# OUTPUT: one PASS or FAIL line per case; exit 1 if any case fails.
# Builds throwaway repositories under a temporary directory (honours TMPDIR) and runs
# the real hooks through real commits and pushes. Every refusal the hooks claim to make
# is exercised, so a hook that can only say yes fails here.

kit=$(cd "$(dirname "$0")/../kit/githooks" && pwd)
gov=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
fails=0
bs='\'

ok()  { echo "PASS  $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }
expect_ok()   { if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi; }
expect_fail() { # the command must fail AND print the refusal text in $why
  if out=$("$@" 2>&1); then bad "$label"; return; fi
  if printf '%s\n' "$out" | grep -q -- "$why"; then ok "$label"; else bad "$label (failed, but not with: $why)"; fi
}

newrepo() { # newrepo <name>: a repository with the kit active and one pushed commit
  git init -q --bare "$work/$1.git"
  git init -q "$work/$1"
  cd "$work/$1" || exit 2
  git config user.name selftest
  git config user.email selftest@example.invalid
  git config commit.gpgsign false
  git config core.autocrlf false
  cp -r "$kit" .githooks
  git config core.hooksPath .githooks
  git remote add origin "$work/$1.git"
  echo one > a.txt
  git add a.txt .githooks
  git commit -q -m "Add the first file"
  git push -q -u origin HEAD 2>/dev/null
}

setconf() { # setconf <key> <value>
  sed "s|^$1=.*|$1=$2|" .githooks/governance.conf > .githooks/governance.conf.new
  mv .githooks/governance.conf.new .githooks/governance.conf
}

commit() { # commit <message>: a new change committed with that message
  echo "$1" >> a.txt
  git add a.txt
  printf '%s\n' "$1" > "$work/message.txt"
  git commit -q -F "$work/message.txt"
}

# ---- commit-msg ----
newrepo msg
why="commit-msg:"
label="plain subject is accepted";            expect_ok   commit "Add a second line"
label="subject and body are accepted";        expect_ok   commit "Add a third line

The body explains why."
label="non-ASCII byte is refused";            expect_fail commit "$(printf 'Add a dash \342\200\224 here')"
git reset -q
label="tab is refused";                       expect_fail commit "$(printf 'Add a\ttab')"
git reset -q
label="73-character subject is refused";      expect_fail commit "$(printf '%073d' 0 | tr 0 x)"
git reset -q
label="72-character subject is accepted";     expect_ok   commit "$(printf '%072d' 0 | tr 0 x)"
label="non-blank line 2 is refused";          expect_fail commit "Add a line
and continue on line 2"
git reset -q
label="AI trailer is refused when off";       expect_fail commit "Add a line

Co-Authored-By: Claude <noreply@anthropic.com>"
git reset -q
label="human co-author is accepted";          expect_ok   commit "Add a line with a colleague

Co-Authored-By: A Colleague <colleague@example.invalid>"
setconf attribution on
label="AI trailer is accepted when on";       expect_ok   commit "Add a line with a trailer

Co-Authored-By: Claude <noreply@anthropic.com>"
setconf id_regex '^T[0-9][0-9]: '
label="missing id is refused when required";  expect_fail commit "Add a line with no id"
git reset -q
label="id is accepted when required";         expect_ok   commit "T07: add a line with its id"
label="revert subject is exempt from the id"; expect_ok   commit 'Revert "T07: add a line with its id"'
label="range audit finds nothing to refuse";  expect_ok   sh .githooks/check-commit-msg.sh --range HEAD~2..HEAD
git commit -q --no-verify --allow-empty -m "Slip past the hook with no id"
why="must match"
label="range audit sees a bypassed commit";   expect_fail sh .githooks/check-commit-msg.sh --range HEAD~1..HEAD

# ---- pre-push: history and tags ----
newrepo push
why="pre-push REJECT"
commit "Add a second line"
label="fast-forward push is accepted";        expect_ok   git push origin HEAD
git commit -q --amend -m "Rewrite a pushed commit"
label="force-push of a rewrite is refused";   expect_fail git push --force origin HEAD
git reset -q --hard '@{u}'
git branch side
git push -q origin side 2>/dev/null
label="branch deletion is refused";           expect_fail git push origin --delete side
git tag light
label="lightweight tag is refused";           expect_fail git push origin light
git tag -a v1.0.0 -m "Release 1.0.0"
label="annotated tag is accepted";            expect_ok   git push origin v1.0.0
commit "Add a third line"
git tag -f -a v1.0.0 -m "Release 1.0.0 again" >/dev/null
label="moved tag is refused";                 expect_fail git push --force origin v1.0.0

# ---- pre-push: public-safety scan ----
newrepo scan
why="public-safety: leak.txt:1"
setconf publishes true
git add .githooks/governance.conf
git commit -q -m "Mark this repository as publishing"
label="clean tree is pushed";                 expect_ok   git push origin HEAD

leak() { # leak <label-text> <content>: commit the content, expect the push refused, then revert
  printf '%s\n' "$2" > leak.txt
  git add leak.txt
  git commit -q -m "Add a file that must not be published"
  label="$1 is refused"
  expect_fail git push origin HEAD
  git reset -q --hard HEAD~1
}
leak "Windows user-home path" "see C:${bs}Users${bs}someone${bs}notes.txt"
leak "escaped user-home path" "\"C:${bs}${bs}Users${bs}${bs}someone\""
leak "macOS user-home path"   "open /Us""ers/someone/notes.txt"
leak "tailnet name"           "http://box.example.ts"".net:5173"
leak "tailnet address"        "ping 100.10""1.2.3"
leak "hardware address"       "radio at AA:BB:CC:00"":11:22"
leak "private key"            "-----BEGIN OPENSSH PRIV""ATE KEY-----"
leak "credential"             "token gh""p_abcdefghijklmnopqrstuvwxyz0123"
leak "this machine's name"    "served from $(hostname | tr 'A-Z' 'a-z')"

printf '%s\n' "ordinary text, version 100.2.3.4, time 12:30:45" > fine.txt
git add fine.txt
git commit -q -m "Add an ordinary file"
label="ordinary text is pushed";              expect_ok   git push origin HEAD

printf '%s\n' "open /Us""ers/someone/notes.txt" > doc.txt
printf '%s\n' '^doc\.txt:' > .githooks/safety-allow
git add doc.txt .githooks/safety-allow
git commit -q -m "Add an allowed example path"
label="allow-listed line is pushed";          expect_ok   git push origin HEAD

# Binary files are read as bytes (kit 1.1): a picture's metadata or a saved .blend can
# hold a home-folder path that a text-only scan never sees.
binleak() { # binleak <label-text> <content>: commit it inside a binary file, expect the push refused, then revert
  printf 'BIN\000\001\002%s\000tail' "$2" > leak.bin
  git add leak.bin
  git commit -q -m "Add a binary file that must not be published"
  label="$1 inside a binary file is refused"
  expect_fail git push origin HEAD
  git reset -q --hard HEAD~1
}
why="public-safety: leak.bin:binary"
binleak "Windows user-home path" "C:${bs}Users${bs}someone${bs}Documents"
binleak "this machine's name"    "$(hostname | tr 'A-Z' 'a-z')"

printf 'BIN\000\001\002ordinary bytes, version 100.2.3.4, time 12:30:45\000' > fine.bin
git add fine.bin
git commit -q -m "Add an ordinary binary file"
label="ordinary binary file is pushed";       expect_ok   git push origin HEAD

printf 'BIN\000see C:%sUsers%ssomeone%sDocuments\000' "$bs" "$bs" "$bs" > kept.bin
printf '%s\n%s\n' '^doc\.txt:' '^kept\.bin:binary:' > .githooks/safety-allow
git add kept.bin .githooks/safety-allow
git commit -q -m "Add an allowed binary file"
label="allow-listed binary file is pushed";   expect_ok   git push origin HEAD

# ---- adopt.sh ----
adopt() { sh "$gov/tools/adopt.sh" "$@"; }
nothing_staged() { [ -z "$(git -C "$1" diff --cached --name-only)" ]; }
conf_has() { grep -Fqx -- "$2" "$1/.githooks/governance.conf"; }
ws="$work/ws"
mkdir "$ws" "$ws/fresh" "$ws/bare-folder"
git init -q "$ws/idsrc"
git -C "$ws/idsrc" config user.name selftest
git -C "$ws/idsrc" config user.email 1+selftest@users.noreply.github.com

why="no repo-local identity"
label="adopt refuses a folder with no identity to use";  expect_fail adopt "$ws/bare-folder"
label="a refused adopt wrote nothing";                   expect_ok   test ! -e "$ws/bare-folder/.git" -a ! -e "$ws/bare-folder/.githooks"

label="adopt sets up a folder that is not a repository"; expect_ok   adopt "$ws/fresh" --identity-from "$ws/idsrc" --publishes
cd "$ws/fresh" || exit 2
git config commit.gpgsign false
label="it is on main with the copied identity";          expect_ok   test "$(git symbolic-ref --short HEAD)/$(git config --local user.email)" = "main/1+selftest@users.noreply.github.com"
label="its hooks are on";                                expect_ok   test "$(git config --local core.hooksPath)" = .githooks
label="its settings say a push publishes";               expect_ok   conf_has . publishes=true
label="its adoption point is root";                      expect_ok   conf_has . adopted=root
label="its profile and .gitattributes exist";            expect_ok   test -f docs/GOVERNANCE.md -a -f .gitattributes
label="the profile says a push publishes";               expect_ok   grep -q '^| A push publishes | Yes |$' docs/GOVERNANCE.md
label="adopt staged nothing";                            expect_ok   nothing_staged .
why="unknown revision\|Needed a single revision\|bad revision\|ambiguous argument"
label="adopt committed nothing";                         expect_fail git rev-parse --verify HEAD
git add .gitattributes .githooks docs/GOVERNANCE.md
printf '%s\n' "$(printf '%073d' 0 | tr 0 x)" > "$work/message.txt"
why="commit-msg:"
label="its first commit is checked by the hook";         expect_fail git commit -q -F "$work/message.txt"
label="a good first commit is accepted";                 expect_ok   git commit -q -m "Add the governance profile and hooks"
git commit -q --no-verify --allow-empty -m "$(printf '%073d' 0 | tr 0 x)"
why="1 commit(s) since adoption that the hook would refuse"
label="the audit checks a root adoption from the start"; expect_ok   sh -c "sh '$gov/tools/audit.sh' '$ws' | grep -q -- '$why'"

why="looks adopted already"
label="adopt refuses a repository adopted already";      expect_fail adopt "$ws/fresh"

git init -q "$ws/old"
cd "$ws/old" || exit 2
git config user.name selftest
git config user.email 1+selftest@users.noreply.github.com
git config commit.gpgsign false
git config core.autocrlf false
echo one > a.txt
git add a.txt
git commit -q -m "Add the first file"
head=$(git rev-parse HEAD)
label="adopt sets up a repository with history";         expect_ok   adopt "$ws/old" --bytes --id-regex '^T[0-9][0-9]: '
label="its adoption point is the commit before";         expect_ok   conf_has . "adopted=$head"
label="its id scheme is recorded as given";              expect_ok   conf_has . 'id_regex=^T[0-9][0-9]: '
label="its line endings are byte-faithful";              expect_ok   grep -qx '\* -text' .gitattributes
label="adopt staged nothing there either";               expect_ok   nothing_staged .
label="and made no commit";                              expect_ok   test "$(git rev-parse HEAD)" = "$head"

git init -q "$ws/own"
cd "$ws/own" || exit 2
git config user.name selftest
git config user.email 1+selftest@users.noreply.github.com
git config core.hooksPath tools/githooks
label="adopt accepts a repository with its own hooks";   expect_ok   adopt "$ws/own"
label="it keeps them and gets only a profile";           expect_ok   test "$(git config --local core.hooksPath)" = tools/githooks -a ! -e .githooks -a -f docs/GOVERNANCE.md

mkdir "$ws/old/sub"
why="inside another repository"
label="adopt refuses a folder inside a repository";      expect_fail adopt "$ws/old/sub" --identity-from "$ws/idsrc"

# ---- parallel work: the hooks in a linked worktree ----
newrepo wt
git worktree add -q .worktrees/a -b task/a
cd .worktrees/a || exit 2
why="commit-msg:"
label="a commit in a linked worktree is checked";        expect_fail commit "Add a line

Co-Authored-By: Claude <noreply@anthropic.com>"
git reset -q
label="a good commit in a linked worktree is accepted";  expect_ok   commit "Add a line on the task branch"
git push -q origin task/a 2>/dev/null
git commit -q --amend -m "Rewrite a pushed task commit"
why="pre-push REJECT"
label="a push from a linked worktree is checked";        expect_fail git push --force origin task/a

# ---- parallel work: the audit ----
ws2="$work/ws2"
mkdir "$ws2"
git init -q -b main "$ws2/p"
cd "$ws2/p" || exit 2
git config user.name selftest
git config user.email 1+selftest@users.noreply.github.com
git config commit.gpgsign false
git config core.autocrlf false
echo one > a.txt
echo '.worktrees/' > .gitignore
git add a.txt .gitignore
git commit -q -m "Add the first file"
git worktree add -q .worktrees/a -b task/a
git worktree add -q "$ws2/p-b" -b task/b
echo two > .worktrees/a/b.txt
git -C .worktrees/a add b.txt
git -C .worktrees/a commit -q -m "Add a second file on the task branch"
echo loose > "$ws2/p-b/c.txt"
audit() { sh "$gov/tools/audit.sh" "$ws2"; }
audit_has() { audit | grep -q -- "$1"; }
audit_closed() { # the audit ran, and reports no worktree and no unmerged branch
  out=$(audit)
  printf '%s\n' "$out" | grep -q '^audit: 1 repositories' || return 1
  ! printf '%s\n' "$out" | grep -q -e 'linked worktree' -e 'not merged'
}
label="the audit lists a nested linked worktree";        expect_ok   audit_has 'linked worktree \.worktrees/a on task/a '
label="the audit lists a sibling one and its loose file"; expect_ok  audit_has 'p-b on task/b, 1 uncommitted path(s)'
label="a sibling worktree is not counted as a repository"; expect_ok audit_has '^audit: 1 repositories'
label="the audit lists a branch that is not merged";     expect_ok   audit_has '1 local branch(es) not merged into main: task/a$'
git worktree add -q "$ws2/p-c" -b task/c
rm -rf "$ws2/p-c"
label="the audit lists a worktree whose folder is gone"; expect_ok   audit_has 'p-c, but the folder is gone'
git worktree prune
git branch -q -d task/c
git merge -q --no-ff -m "Merge task a" task/a
git worktree remove .worktrees/a
git branch -q -d task/a
rm "$ws2/p-b/c.txt"
git worktree remove "$ws2/p-b"
git branch -q -d task/b
label="after the close the audit lists none of them";    expect_ok   audit_closed

cd / && rm -rf "$work"
echo
if [ "$fails" -eq 0 ]; then echo "selftest: PASS"; else echo "selftest: FAIL ($fails)"; fi
[ "$fails" -eq 0 ]
