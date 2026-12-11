---
name: ci-failure-triage
description: Read a failed CI, merge-queue or validation job and turn it into one answer - what broke, whose change it was, and what happened to your own submission. Use when a queue bot or CI dashboard reports a failed job or a list of failed tests, when a batch job that carried your change failed, when a build log is hundreds of errors long, when asked whether a failure is yours, or when a log you were told exists is not there. Covers separating the one real failure from the collateral, reading a console log by grep rather than in full, fixing the first file-not-found before believing anything after it, judging relatedness by the files your stack touched (three-dot diff), why the wrapper's exit status is not the verdict, addressing a log share by exact path, and reporting both whose bug it is and whether you were ejected.
---

# Triaging a failed CI job

A failed CI job arrives as a job name, a list of red tests, or a bot message. None of those is the
reason. The work is to get from the name to a log line, decide whether that line is your change's
doing, and say what happens to your submission either way.

## Two questions, both answered

**"Whose bug is it?" and "what happened to our submission?" are different questions.** Answering
the first does not answer the second, and the second is the one that needs action. A batch job
carries several submissions, so a failure in anyone's content fails the batch and ejects yours
with it. "Batch failed, bisecting" means the queue is still working out the culprit, which matters
for whether you fix something and not at all for whether you were ejected. You were.

Report both: what broke, and that the payload is out and needs resubmitting.

## One real failure, the rest is collateral

When the first job in a plan fails, the runner tears the plan down and marks everything still in
flight failed or aborted. Most `[FAILURE]` lines in a status listing are therefore not failures.
The tell is attribution: the collateral jobs get blamed on a standing "aborted because the plan was
aborted" ticket, and the one real failure has no such attribution. Chase that one. If it has an
automatic retry and the retry failed too, it is not flaky.

## Grep the console, never read it

A CI console log is full of fold markers, timestamps and progress spam, and can run to megabytes.
Read it with a grep for the runner's own failure markers, then follow the stage it names one level
down to the stage's build log:

```bash
grep -nE "ERROR: Build failed|Failed predecessor|Aborted node|Finished: FAILURE" console.log
grep -nE "error:|FAILED:" <stage>/build.log
```

For a test runner's output, grep the runner's per-failure marker first (`^FAILURE:`, `FAILED`,
`Found [0-9]+ failed`). The list of failing test ids is what shows whether the failures are one
coherent cluster or scattered. Fall back to a JUnit XML only for a message the text log truncated;
the XML holds the same failures and is usually much larger.

**A low pass rate is not a failure count.** A shard that aborts after one failure reports every
test it did not reach as not passed. Count the explicit failure markers, not `n/m passed`.

## Fix the first `file not found`

In a compiler or clang-tidy log, one missing header produces dozens of unrelated errors behind it:
deleted constructors, `override` hiding nothing, unknown type names, bad conversions. Every one
disappears once the header exists. So in a compile failure:

1. Find the first `file not found` (or the first `#error` about a generated file's version).
2. Fix that: usually a generated header that was not generated, a stale compilation database after
   a rebase, or an include path the base just added.
3. Only then read whatever is still there.

Reading past the first missing header wastes the whole budget on symptoms.

## The wrapper's exit status is not the verdict

A tool run through a wrapper (`time`, a harness, `tee`, a script that echoes its own status)
reports the wrapper's status, not the tool's. A failed lint and a failed build have both shown up
as exit 0 that way. Read the tool's own verdict line in the log (`PASSED`, `Plan failed`,
`Subcommand failed (rc: N)`, `All done! n/n`) and quote it; treat the process exit code as a hint
at most.

## Is it ours? Judge by the files, not by the feeling

Compare the failing tests' paths against what the change actually touches, and say so plainly
either way:

```
14 failures, all under cli/test/ -- CLI help text.
The payload touches tools/loadtest/ and engine/tools/check/.  Not ours.
```

**Two dots is the wrong way to ask what your commits touch.** `git diff A..B` is a tree diff, so
it also reports everything the base branch changed since your merge-base, which on a branch a few
days old is most of the repo, and will happily "show" that your stack edits the file the failure
is in. Use three dots, which diffs from the merge-base:

```bash
git diff --name-only origin/<base>...HEAD       # the whole stack
git diff --name-only <payload-base>^ <payload-tip>   # one payload
```

Three dots is also the form to prefer over `$(git merge-base ...)`: the same output without a
command substitution. Observed: the two-dot form said a stack touched a file it had never edited,
and nearly had someone else's build break attributed to it. Three dots showed eleven files, none
of them that one.

## Address the log share by exact path

CI logs usually live on a large network share, one directory per master, job and build. Two rules:

- **Never enumerate it.** No `ls` on the root or on a `jobs/` directory; the share holds every
  failed build from every master and the listing takes minutes or hangs. Build the full path from
  the job URL (`https://<master>/job/<job>/<build>/` maps to `<share>/<master>/jobs/<job>/<build>/`)
  and probe fully specified candidates when the master is unknown.
- **A missing mount looks like a missing log.** `No such file or directory` on a path that should
  exist, with an empty root-owned mount point and nothing in `mount`, means the share is not
  mounted, not that the build was never logged. Check the mount before concluding anything.

The job directory's name is often not the name the bot reported: a validation job may carry the
plan id and drop a suffix, a standing job uses its own global build counter. Read the path off the
job URL rather than constructing it from an id.

## Before reporting

- The one real failure is named, with the log line and the file it came from.
- Collateral failures are called collateral, not listed as findings.
- Relatedness is argued from the three-dot file list, not from the pass rate.
- The fate of the submission is stated separately from whose bug it is.

