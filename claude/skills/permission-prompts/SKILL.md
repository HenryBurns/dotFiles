---
name: permission-prompts
description: Diagnose why a Bash command prompted or was refused in Claude Code - the two gates (command allowlist, workspace path), the hook allow that overrides them, the third check no hook overrides, what reloads without a restart, and the command shapes that prompt on their own (`${VAR}`, `$'...'`, `python3 -c`, a sed script carrying `+` or `$`, an unquoted `@{u}`, `$((n+60))`, a loop past the variant cap). Use when a read-only command prompts, before adding an allow rule or an additionalDirectories entry, when writing a verification harness for the guard, or when a prompt appears right after editing settings.json or the hook.
---

# Why a command prompted

Nearly every prompt on a read-only command gets misdiagnosed the same way: "it needs another
allow rule." Six separate causes were once blamed on a missing rule in a single session, and the
real causes were the path gate, the restart requirement, and the permission check's own parsing.
Diagnose before adding anything.

## The two gates, and the one override

A Bash command runs unprompted only if **both** pass:

1. **The command gate.** Every segment of the command matches an allow rule in `settings.json`.
   In a compound (`a && b | c`), one uncovered segment prompts the whole line.
2. **The path gate.** Every path the command touches resolves inside the workspace: the project
   directory or `permissions.additionalDirectories`.

A `PreToolUse` hook returning `allow` overrides both. That is how the write guard clears a
verified read-only compound that reads outside the workspace, and it is why a hook `allow` is the
only decision with real blast radius: reads should flow unprompted, writes should prompt.

The path gate is the one that gets missed, because its refusal looks identical to the command
gate's. `ls -la ~/.bashrc` prompts with `Bash(ls:*)` allowed, because it resolves outside the
workspace. The same `ls` on a file under the project runs. The tilde is irrelevant; only where
the path resolves matters. A directory that keeps prompting on plain reads belongs in
`additionalDirectories`, not in a wider command rule.

## The third check, which no hook overrides

Some commands are refused with the guard's `allow` on record. `echo "${HOME}"` is refused where
`echo "$HOME"` runs; a sed script carrying `+` or `$` is refused. The refusal arrives as
`toolDenialKind: "permission-rule"`, indistinguishable from a gate failure except in the
transcript. No character rule explains it (several were measured, each had counterexamples), so
there is nothing to fix in the hook. Rephrase the command; the shapes are tabled below.

## The `cd X && git` quirk

`cd X && git ...` prompts yes/no with no "always allow" offered, even when every segment matches a
rule and `X` is in the workspace. `cd X && ls` and `echo && git` do not. Unlike the third check, a
hook `allow` clears this one, which is why the write guard grants a read-only `cd`-then-`git`
compound. `Bash(git:*)` would not help and would admit every git write.

## What reloads, and what needs a restart

| Change | Takes effect |
|---|---|
| `~/.claude/settings.json` | **restart required** |
| the hook script | next command |
| list files the hook reads | next command |

The hook is spawned as a fresh subprocess per Bash call, so its logic and its list files are
re-read every time. Settings are loaded at startup only. After a settings edit, say so and ask for
a restart; after a hook edit, do not.

## Syntax no rule can cover

`case`/`esac`, variable assignments and `export` are shell syntax, not commands, so no allow rule
ever matches them. Rewrite instead: `cd` with a glob replaces `F=$(ls -d ...|head -1)`, and `cd`
persists between tool calls while environment variables do not. Control flow and `$(...)` **are**
handled: the write guard grants them when every command position is verified read-only and
allowlisted.

**A loop's grant dies past 8 variants.** The hook caps the cartesian product of `for`-loop words
it will expand (`MAX_BINDING_VARIANTS`). Past the cap the body is judged unexpanded, so `$j` stays
literal and any grant that refuses `$`-leading arguments stops applying: the same command prompts
at 5x3 and runs at 2x2. A prompt on a loop over read-only commands means the cap, not a missing
rule. Shrink the loop or split it.

## Shapes that prompt on their own

Each of these prompted on a command whose work was harmless; the harness, not the work, was the
cause. The guard reads most of them correctly and says nothing, so a guard `allow` does not help.

| Shape | What happens | Write instead |
|---|---|---|
| `python3 -c '...'` | an interpreter always asks unless the script resolves to a granted path, and `-c` is code, not a path, so it can never be granted | the purpose-built tool: `check-settings.py` for settings, `ruff check --select E9,F` for syntax, `guard-verdict.py` / `why-prompt.py` / `why-prompted.py` for verdicts |
| `python3 <tool>` | same rule, the interpreter is the command | run the tool directly; the published diagnostics carry a shebang and the executable bit |
| `${VAR}` | prompts where plain `$VAR` runs; bisected down to the braces alone | `$VAR`, and `"$VAR"suffix` where a word character follows |
| `$'x\ny'` | the permission check reads the `\n` as a command separator, so `echo $'x\nrm y'` prompts on an `rm` that never runs | two separate commands, or read the text from a file |
| a sed script with `+` or `$` | `sed -n '/^import/,+2p' f` and `'/a/,/^$/p'` prompt; `'1,3p'` and `'/^def a/,/^def /p'` run (measured over 228 calls: every one with `+` or `$` was refused) | a literal range, or a pattern-to-pattern address without `$` |
| unquoted `@{u}` in a compound | `echo hi && git rev-list --count @{u}...HEAD` prompts; the rev-list alone runs | `'@{u}...HEAD'` |
| `$((n+60))` with a name inside | the check cannot evaluate `n` without running something, so the result could expand to anything; `"$n,60p"` allows, the arithmetic alone asks | see below |

The arithmetic case comes in two shapes with two fixes, and both are common when reading code:

- *Find a symbol, then print around it.* Let the search print its own context and never compute a
  line number: `git grep -n -A60 "PATTERN" -- FILE`, or `-C3` for both sides.
- *Print context around several known lines.* The `for l in ...; do sed -n "$((l-2)),$((l+4))p"`
  shape, which `-A` does not help. Put every literal range in one sed script:
  `sed -n '98,104p;198,204p' f`. One call, no loop, no arithmetic.

`awk '/PAT/{c=7} c&&c--' f` also allows when a count beats a range.

## The harness is not the work

When checking how the guard judges commands, write the harness as plain lines that invoke tools
by their allowlisted path. A `for c in '<command>'; do ...; done` loop, a `python3 -c` wrapper, or
JSON assembled through shell quoting each prompts on its own account, and the next question is
about the scaffolding instead of the guard.

For more than one command, use the batch mode of `guard-verdict.py`. It reads one command per
line from stdin, so there is no loop and no shell quoting:

```sh
~/.claude/tools/guard-verdict.py - < cases.txt          # add --expect ask to gate
```

Write `cases.txt` with the Write tool, so the commands never pass through shell quoting. A case
containing `rm -rf x` would kill a loop-shaped harness, which is exactly what an adversarial case
is for. For a single command:

```sh
printf '{"tool_input":{"command":"CMD"}}' | ~/.claude/hooks/bash-write-guard.py \
  | grep -o '"permissionDecision": "[a-z]*"'
```

Run the harness from the project directory. The guard takes its workspace root from
`CLAUDE_PROJECT_DIR` or the current directory and ignores any `cwd` key in the payload, so a `cd`
into the hooks directory silently makes that the workspace root and changes the verdict. That
produced three wrong answers in one session, each walked back.

The loop shape is handled now: the hook unrolls a literal word list and judges each substituted
command, modelling every `$c` as unquoted (splitting can over-count a flag, never hide one). It
still refuses a word list that is not all literal, such as `$(cat list)` or a glob, and a piece
that expands onto a write-capable command. Both refusals are correct, which is why the batch mode
remains the right harness.

## How to apply

1. **Run `~/.claude/tools/why-prompt.py '<command>'` before adding anything.** It reports
   per-segment rule matches, out-of-workspace paths and the guard's verdict. Only add a rule if it
   says "no rule". For a prompt that already happened, `why-prompted.py` reads the transcript's
   record, which is the authority: it carries the hook's own `permissionDecisionReason`.
2. **After editing `settings.json`, validate it with `~/.claude/tools/check-settings.py`**, never
   a hand-rolled JSON parse. It checks far more than syntax and reports the rule counts. Then ask
   for a restart.
3. **A local tool invoked by absolute path is granted by realpath in a local-grants file**, not by
   a `Bash(...)` rule: an absolute prefix rule would write this machine's home into the published
   `settings.json`. The pattern is both: the realpath grant (live immediately) plus a
   `Bash(~/.claude/tools/<x>:*)` rule for the portable `~` form (needs the restart). Grant
   read-only tools only; a grant overrides both gates.
4. **Run the guard's own suite after any edit to it:** `~/.claude/hooks/bash-write-guard.py
   --test`. The cases live in the file and print their own count. They run with local grants off,
   then run the local-grants cases, because a broken local grant is otherwise indistinguishable
   from an absent one.


## Related

- `write-guard`: the rules for changing the hook itself, its verdict contract, and its traps.
