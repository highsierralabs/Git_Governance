# Repository governance

This repository follows its own baseline, version 1.1 ([BASELINE.md](../BASELINE.md)).
Its thirteen rules and its rules for parallel work apply as written. This page records
the settings it leaves open.

| Setting | Value |
|---|---|
| Branch cycle | Direct commits on `main` |
| Who commits, and when | Agents commit on request |
| Commit unit | One finished change to the rules, the kit or the audit |
| Id scheme | None |
| Attribution | Off |
| Tag scheme | `baseline-vX.Y` when a baseline version is ratified; `kit-vX.Y` when the kit changes |
| Line endings | LF-normalized |
| Gate command | `sh tests/selftest.sh`, then `sh kit/githooks/public-safety.sh` |
| Who pushes, and when | The owner asks |
| A push publishes | Yes: the repository is public |
| Gate-then-amend | Off |
| Parallel work | Shared tree |

## Hooks

This repository runs the kit in place, with the template's settings:

    git config core.hooksPath kit/githooks

The template keeps `publishes=false`, so the public-safety scan is not run by the
`pre-push` hook here. It is the second half of the gate and is run by hand before a
push.

## Additions

- A change to a rule in `BASELINE.md` is ratified by the owner before it is committed,
  and takes a new baseline version.
- A change to a hook comes with a case in `tests/selftest.sh` that fails without it.
