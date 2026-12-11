---
name: failure-fingerprints
description: Write a log signature (a set of regexes over a failed run's logs) that automatically matches every future occurrence of the same bug and no other. Use when a flaky or recurring failure needs a signature so later reproductions are grouped under one ticket, when an auto-generated signature matches only its own run or only one job, when asked whether a failure has happened elsewhere, or before saving or changing any signature in a triage tool. Covers anchoring on the mechanism rather than the reproduction, stripping per-run text, dropping job and branch limiters, the too-broad and too-narrow failure modes, dry-running against real logs, showing the exact regexes before a save, and the lookback search afterwards.
---

# Failure fingerprints

A fingerprint is a set of regexes, each searched within one log of a failed run, plus a
relationship between them (`id1 AND id2`) and optional limiters (job, branch, testbed). It lives on
a leader ticket; when a new failure matches, triage automation files it as a duplicate of the
leader instead of a new ticket. A good one turns ten reports of one bug into one ticket with ten
reproductions. A bad one either hides a different bug under the wrong ticket or catches nothing.

## Match the mechanism, not the reproduction

Auto-generated signatures are built from the first failure's test summary, and they are usually
too narrow to catch anything but their own run:

- They embed run-specific text: the plan or task path, a generated resource name, a timestamp.
- They limit to the first job the failure was seen on, so the same failure on a sibling job or a
  release branch files a new ticket.

The regexes describe the **bug**, not the places it has surfaced so far. A test name, a subtest, a
job or a branch is where the bug happened to show; the same bug in a different test is the same
issue and should land on the same leader. Ask: what does every occurrence of this bug log, no
matter which test triggered it?

1. **Anchor on the server-side evidence**: the error the component returned, the log line the
   broken code path writes, in the log that carries it. Two bugs can share
   `AssertionError: suite failed`; they will not share the server error behind it.
2. **Add a client-side symptom only to exclude noise.** A second regex for "any call of this kind
   returned 500" keeps a run that hit the race but recovered on a retry from matching, while still
   catching the race through any entry point.
3. **Strip anything per-run**: plan and task ids, hostnames, timestamps, request ids, generated
   names, absolute paths.
4. **Drop the job limiter** unless the failure really is job-specific. If some scoping is needed,
   scope to a job *pattern*, not to the first job.

## Too broad and too narrow fail differently

- **Too narrow** matches only its own run, so every reproduction files a fresh ticket and the
  failure looks like several unrelated flakes. This is the auto-generated default.
- **Too broad** silently swallows unrelated bugs: a new corruption or crash gets auto-closed as a
  duplicate of an old ticket, and nobody looks at it. This is the worse failure, and it is quiet.

So every regex has to earn its place by what it rules out as well as what it catches. A fingerprint
with one generic pattern (`Traceback`, `exit code 1`) is not a fingerprint.

## Dry-run against real logs before saving

1. `grep -cE` the candidate against a failing run (must match), a passing run of the same test
   (must not), and a *different* failure in the same test (must not).
2. Run the tool's validator across the leader, every known reproduction, and at least one ticket
   that must not match. The contract is: leader and every match target hit, no non-match target
   hits.
3. If the tool's engine is RE2 (most are): no backreferences, no lookaround. Rewrite rather than
   discover this on save.

A validator that reports a match tells you the regex is right for those runs. It does not tell you
the regex is right.

## Show the regexes, then ask

A save acts under the person's name: it rewrites the ticket's signature field, auto-dupes every
future match to the leader, usually announces itself in a channel, and can overwrite a signature
someone else reviewed. So before any save, update, or move that rewrites one, show:

1. **The regexes exactly as they would be saved**, each with its log set, the relationship, and any
   limiters. If one is being replaced, the current one beside it, with who saved it and when.
2. **What each regex adds**: what it pins down that the others do not, what it rules out, and what
   the whole catches that the old one missed, with the validation result.

Then ask for permission and wait. A passing validation is not permission, and neither is earlier
agreement that a fingerprint is needed: the exact regexes are what get approved. If they change
after approval, show them again.

## After the save: the lookback

A saved fingerprint matches failures that arrive afterwards. The earlier reproductions are found
only by a lookback search, and in some tools only one save route starts one. Reach back at least to
the first known instance of the failure, plus a margin; if a specific commit or new test is
suspected of starting it, reach back past that. Use a short default window only when nothing is
known, and propose the window together with the regexes.

A save's success is not proof a search ran. Confirm the search finished, that it is yours and newer
than the save, and read its hits: a row already linked to the leader is a known reproduction; any
other row is either a new reproduction to link, or a sign the regex is too broad.

