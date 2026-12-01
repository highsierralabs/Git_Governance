# Git governance baseline

Version 1.1, ratified 2026-12-01. Version 1.0 was ratified 2026-11-29; 1.1 adds the
rules for parallel work and their four settings, and says in rule 3 who commits under
each mode.

This is the set of git rules common to every repository that adopts it. A repository
adopts it by carrying a profile (see `PROFILE_TEMPLATE.md`) that fills in the settings
the rules leave open.

The rules are the shared layer of RHACO-SOP-20260708-001 v4 (Git Repository Governance)
and its Amendment A1, with the observatory-specific machinery removed. That SOP stays
the authority for the RHACO repository; it is stricter than this baseline everywhere
they overlap, so RHACO conforms without change. The rules for parallel work draw on
RHACO-SOP-20260704-001 v3 (Branch-Worktree Patch Cycle), which stays the authority for
code changes in the RHACO repository.

A profile may tighten a rule or fill in a setting. It may loosen a rule only where the
rule names a setting.

## Rules

1. **Identity.** Commits use a repo-local `user.name` and `user.email`. The email is the
   owner's GitHub noreply address. A machine-default or `.local` identity is a finding.

2. **Branch.** Work commits directly on the default branch unless the profile defines a
   branch cycle.

3. **Who commits.** A commit is a deliberate act by a person or an agent closing a unit
   of work. The profile says whether an agent commits only on request or on its own at
   closeout. When several agents work in one working tree, one of them commits. In a
   task-branch cycle each agent commits on its own branch and one integrator commits to
   the default branch.

4. **No automated commits.** No hook, script or scheduled task stages files or creates
   commits. Hooks validate only. Adds are path-scoped: no `git add -A`, `git add .` or
   `git commit -a`. An unattended commit can snapshot half-finished work and makes the
   history a poor record of what was decided.

5. **Commit unit.** One commit per deliverable unit, as the profile defines the unit.
   Unrelated changes are not swept into one commit.

6. **Message grammar.** The whole message is printable ASCII plus LF: no em dashes,
   curly quotes, ellipsis characters or tabs. The subject is imperative and at most 72
   characters. Line 2 is blank. Where the profile defines an id scheme, the subject
   carries the id. Merge and revert subjects are exempt from the length and id checks.
   ASCII-only exists because a Windows console once corrupted a dash in a commit message
   and the damage spread to the next one.

7. **Attribution.** No AI attribution in commit messages or pull request bodies, unless
   the profile turns it on.

8. **History immutability.** A pushed commit, branch or tag is never amended, rebased,
   force-pushed or deleted. Corrections are new commits or `git revert`. Amending a
   commit that has not been pushed is allowed. The only way through this rule is the
   exception procedure below.

9. **Tags.** Annotated tags only. A tag is never moved. Tags are pushed with
   `--follow-tags`. The profile names the tag scheme.

10. **Tracking boundary.** `.gitattributes` states the line-ending policy outright, one
    of two: byte-faithful (`* -text`) for evidence and data, or LF-normalized
    (`* text=auto eol=lf`) for software. A change to `.gitattributes` or `.gitignore` is
    its own deliberate commit. Ignored files are never force-added.

11. **Gate before push.** The profile names the gate command. It is green over the
    committed tree before a push. A repository with no gate says so in its profile and
    says what is relied on instead. A check is never relaxed to make a gate pass, and a
    red gate is reported as red.

12. **Push.** The profile says who pushes and when. Where a push publishes, the tracked
    files hold no user-home paths, machine or tailnet names, tailnet addresses, device
    serials, hardware addresses, private keys or credentials, and the push waits for
    the owner's word unless the profile says otherwise.

13. **Clean tree.** `git status` is read at session open. Anything uncommitted is
    classified before new work starts: someone's work in flight, a forgotten artifact,
    or a stray file. At closeout the tree is clean, or what remains is reported.

## Parallel work

A profile picks one of two modes. Both share the first two rules.

1. **Disjoint paths.** Before parallel work starts, the orchestrator gives each agent a
   set of paths no other agent holds. An agent writes only inside its set. A defect
   found elsewhere is reported, not fixed.
2. **Shared files serialize.** Manifests, lockfiles, configs and shared contracts have
   one owner. A change to them is requested from that owner and is not made in
   parallel.

**Shared tree** (the default). All agents work in the one working tree.

3. Only the committing agent runs git commands that write: `add`, `commit`, `stash`,
   `reset`, `restore`, `checkout`, `clean`. The others do not touch the index or
   anyone's working files through git.

**Task branches.** Each agent works in its own linked worktree. This is a branch cycle
in the sense of rule 2.

4. The primary tree stays on the default branch.
5. The integrator creates one branch and one worktree per task, named and placed as the
   profile says. Two agents never share a worktree.
6. An agent commits only on its own branch, in its own worktree. It does not merge,
   tag, push or touch the default branch.
7. Ignored files do not appear in a new worktree. The profile says how a worktree gets
   its dependencies, and the task's gate must run the worktree's code, not the primary
   tree's.
8. Merges serialize. The integrator merges one finished branch at a time, in the
   primary tree, with `--no-ff`, after that task's gate is green in its worktree.
9. The gate runs again over the merged default branch before the next merge or a push.
   A green worktree does not make a green merge.
10. Task branches are not pushed unless the profile says so. A pushed branch falls
    under rule 8 and is never deleted.
11. At close each merged branch is removed with `git branch -d` and its worktree with a
    plain `git worktree remove`. `git worktree list` shows only the primary tree, or
    what remains is reported.
12. Before the merge, a task is undone by removing its branch and worktree. After it,
    by `git revert -m 1` on the merge commit.

## Settings a profile fills in

| Setting | Rule | Default |
|---|---|---|
| Branch cycle | 2 | Direct commits on the default branch |
| Who commits, and when | 3 | Agents commit on request |
| Commit unit | 5 | One finished task or milestone |
| Id scheme | 6 | None |
| Attribution | 7 | Off |
| Tag scheme | 9 | `<artifact>-vX.Y.Z` |
| Line endings | 10 | LF-normalized |
| Gate command | 11 | None; the profile must say so |
| Who pushes, and when | 12 | The owner asks |
| A push publishes | 12 | No |
| Gate-then-amend | 11 | Off |
| Parallel work | Parallel work | Shared tree |
| Worktree location | Parallel work 5 | `.worktrees/<task>/`, gitignored |
| Task branch names | Parallel work 5 | `task/<id>` |
| Task branches pushed | Parallel work 10 | No |

The last three apply only where parallel work runs on task branches.

**Gate-then-amend** (Amendment A1 of the source SOP). Where it is on, the last commit
before a push is gated over the committed tree, then amended while still unpushed, body
only, to carry the gate's own result line, then pushed. The result in the body is then a
measurement of the tree it travels with.

## Exception procedure for rewriting pushed history

Rule 8 stands. This is the one sanctioned way through it. It is never routine: each use
is approved on its own, and a shape that recurs means the practice behind it is wrong.

1. **Written approval first.** Before any step, the owner approves a written statement
   of the exact acts, the refs they touch, why a forward revert is not enough, and the
   history expected afterwards.
2. **Clean, pushed, backed up.** The tree is clean, local and remote heads agree, and a
   copy of the repository exists outside it. That copy is the only rollback once the
   rewrite is pushed.
3. **First stop, before the local rewrite.** Present every ref, local, remote and
   remote-tracking (`git for-each-ref`, `git ls-remote origin`), each with its fate:
   rewritten, deleted, or untouched with the reason it cannot reach the removed
   content. List worktrees and stashes too. Present the commands in order and the
   checks that will prove the result. The owner approves.
4. **Second stop, before the push.** The local rewrite is recoverable and the push is
   not. After the local checks pass, the owner approves the push separately.
5. **Verify as a stranger would.** `git ls-remote origin` matches the approved end
   state, and a fresh clone into an empty directory shows the expected history and none
   of the removed content.
6. **Record.** Old and new head hashes, the ref table with each fate confirmed, the
   fresh-clone result, and every copy outside git's reach (backups, other clones, CI
   caches, anyone who already pulled). Rewriting history does not recall what already
   left.

## Enforcement

| Rule | Checked by |
|---|---|
| 6, 7 | `commit-msg` hook, at every commit |
| 8, 9 | `pre-push` hook: refuses a non-fast-forward, a ref deletion, a moved tag and a lightweight tag |
| 12 | `pre-push` hook, where the profile says a push publishes: scans the pushed tree |
| 1, 10, 13, and whether hooks and a profile are present | `tools/audit.sh`, read-only, across the workspace |
| 2, 3, 4, 5, 11 | Discipline. Nothing mechanical checks these. |
| Parallel work | Discipline, with two aids. The hooks run in a linked worktree as they do in the primary tree. `tools/audit.sh` lists each repository's linked worktrees and the local branches not merged into the one checked out. |

Hooks bind every tool that commits through git, whichever agent drives it. A hook
bypass (`--no-verify`) is a finding to report, not a convenience. The audit shows
commits made since adoption that the hook would have refused.
