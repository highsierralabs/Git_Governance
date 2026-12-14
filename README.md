# Git governance

One set of git rules for a workspace of unrelated repositories, the hooks that enforce
the parts a machine can check, and an audit that shows where each repository stands.

Status: baseline version 1.1, ratified 2026-12-01. Kit version 1.1. Audit version 1.1.

| Path | What it is |
|---|---|
| `BASELINE.md` | The thirteen rules, the rules for parallel work, the settings they leave open, and the exception procedure for rewriting pushed history |
| `PROFILE_TEMPLATE.md` | The page a repository carries to adopt the baseline |
| `kit/githooks/` | The hooks, copied whole into an adopting repository |
| `tools/adopt.sh` | Sets a new or existing repository up to follow the baseline |
| `tools/audit.sh` | Read-only report on every git repository in a workspace, with its linked worktrees and unmerged branches |
| `tests/selftest.sh` | Runs the hooks, `adopt.sh` and the audit's worktree report through real commits and pushes in throwaway repositories |

## Adopting it in a repository

    sh tools/adopt.sh <repo-dir> [--publishes] [--bytes] [--attribution]
                      [--id-regex <ere>] [--identity-from <other-repo-dir>]

`<repo-dir>` is a repository, or a folder that is not one yet, which is initialised on
`main`. The script checks first and writes only if every check passes. It then:

- copies the repo-local identity of another repository, if this one has none;
- writes `.gitattributes` if there is none (`--bytes` for byte-faithful, LF otherwise);
- copies `kit/githooks/` to `.githooks/`, fills in `governance.conf` and switches the
  hooks on. `adopted` is the current head, or `root` in a repository with no commit
  yet, in which case every commit is checked;
- writes `docs/GOVERNANCE.md` from the template with the rows it can fill;
- with `--publishes`, runs the public-safety scan over the current head and lists what
  to settle before the next push.

It never stages, commits or pushes: baseline rule 4 applies to it too. It ends by
printing the commands that remain. What is left for a person or an agent:

1. Fill in the empty rows of `docs/GOVERNANCE.md`: who commits, the commit unit, the
   gate command, who pushes.
2. Stage the new files by path and commit them.
3. Settle each scan finding: fix the file, or add a line to `.githooks/safety-allow`
   with the reason beside it in the profile. The scan reads binary files too (pictures,
   video, saved project files), as bytes, and reports them as `<path>:binary`; a line
   matching `<path>:binary:` allows one.
4. In a repository whose changes go through plans, take this one through the plan that
   will own `.githooks/` and `docs/GOVERNANCE.md`.

A repository that already has working hooks keeps them: the script leaves
`core.hooksPath` alone and writes only the profile, and the audit lists its hooks as
`own`. A repository that already has `.githooks/` is refused, and nothing is written.

`core.hooksPath` is a local setting, so every new clone needs
`git config core.hooksPath .githooks` run once.

## Running the checks

    sh tests/selftest.sh              # the kit, adopt.sh and the audit do what they say, 70 cases
    sh tools/audit.sh                 # every repository beside this one
    sh tools/audit.sh /path/to/dir    # every repository in another folder

The hooks and scripts are POSIX shell and need only git, which on Windows brings its
own shell. The audit never fetches, so its ahead and behind counts are as of the last
fetch.

## What the hooks do not do

They validate. They never stage, write, commit or push. They cannot see whether a gate
ran, whether a commit holds one unit of work, or who decided to commit; those rules
rest on the people and agents doing the work.
