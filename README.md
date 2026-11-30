# Git governance

One set of git rules for a workspace of unrelated repositories, the hooks that enforce
the parts a machine can check, and an audit that shows where each repository stands.

Status: baseline version 1.0, ratified 2026-11-29. Kit version 1.0.

| Path | What it is |
|---|---|
| `BASELINE.md` | The thirteen rules, the settings they leave open, and the exception procedure for rewriting pushed history |
| `PROFILE_TEMPLATE.md` | The page a repository carries to adopt the baseline |
| `kit/githooks/` | The hooks, copied whole into an adopting repository |
| `tools/audit.sh` | Read-only report on every git repository in a workspace |
| `tests/selftest.sh` | Runs the hooks through real commits and pushes in throwaway repositories |

## Adopting it in a repository

1. Copy `kit/githooks/` into the repository as `.githooks/`.
2. Edit `.githooks/governance.conf`: the id scheme if there is one, `attribution`,
   `publishes`, and `adopted` set to the commit that precedes adoption.
3. Copy `PROFILE_TEMPLATE.md` to `docs/GOVERNANCE.md` and fill in the table.
4. Make sure `.gitattributes` states the line-ending policy. The hooks need LF.
5. Commit those files, then switch the hooks on in this clone:
   `git config core.hooksPath .githooks`. That setting is local, so every new clone
   repeats this step.
6. Where a push publishes, run `sh .githooks/public-safety.sh` once before the first
   push and settle each finding: fix it, or add a line to `.githooks/safety-allow` with
   the reason beside it in the profile.

A repository that already has working hooks keeps them. It adopts by carrying a profile
and meeting the rules; the audit lists its hooks as `own`.

## Running the checks

    sh tests/selftest.sh              # the kit refuses what it says it refuses
    sh tools/audit.sh                 # every repository beside this one
    sh tools/audit.sh /path/to/dir    # every repository in another folder

The hooks and scripts are POSIX shell and need only git, which on Windows brings its
own shell. The audit never fetches, so its ahead and behind counts are as of the last
fetch.

## What the hooks do not do

They validate. They never stage, write, commit or push. They cannot see whether a gate
ran, whether a commit holds one unit of work, or who decided to commit; those rules
rest on the people and agents doing the work.
