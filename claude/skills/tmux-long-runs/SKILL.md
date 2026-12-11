---
name: tmux-long-runs
description: Run a long build, test, benchmark or batch job so that it survives the session that started it and leaves a readable record - a detached, named tmux session writing to a log file that ends with an exit-status line. Use when a command will run for more than a few minutes, locally or over ssh, when an agent session or IDE restart has killed a background job before, when asked to kick something off and check on it later, when a run finished but its exit status is unknown, or when deciding between the Bash tool's background mode, nohup, timeout and tmux. Covers the one-line launch, the exit line and timestamps, waiting without attaching, reading progress, why not timeout or a tail pipe, stopping a run cleanly, and the remote variant.
---

# Long runs in tmux

A background job that belongs to an agent session dies with it: a restart, a dropped ssh
connection or a closed IDE sends SIGTERM and the work is thrown away, often after most of the
compile is done. A detached tmux session belongs to the machine, so it survives all of that, and a
person can attach to it to watch or intervene.

Short commands still run in the foreground. This is for anything that takes more than a few
minutes: builds, test suites, benchmarks, linters over a directory, data migrations.

## The launch

```bash
tmux new-session -d -s <name> "cd <dir> && <command> > /tmp/<name>.log 2>&1; echo EXIT=\$? >> /tmp/<name>.log"
```

Each piece is load-bearing:

- **`-d -s <name>`**: detached, and named after the work (`release-build`, `drain-test`), not
  after the tool. A name that says what is running is what makes `tmux ls` useful a day later.
- **`> /tmp/<name>.log 2>&1`**: both streams, one file, unpiped. The file is the only record that
  outlives the session.
- **`echo EXIT=\$? >> ...`**: the session vanishes when the command ends and takes the exit status
  with it. Without this line a finished run and a crashed one look identical. The `\$` matters:
  it is expanded inside the session, not by the shell that launched it.
- **`cd <dir> &&`** rather than relying on the launching shell's directory: the session starts in
  tmux's default directory, which is usually not where you are.

For a measurement, wrap the command in `date -Is` on either side and `time`; a run that has to be
abandoned still yields a partial number.

## Waiting and checking

Wait on the file, not the session, and never by attaching:

```bash
until grep -q '^EXIT=' /tmp/<name>.log; do sleep 15; done; tail -3 /tmp/<name>.log
```

Run that wait in the background so the completion notification still arrives, and read the log
when it fires. `tmux ls` showing no session means the command finished or died; `grep EXIT=` tells
you which. Progress is `tail` on the log; a quiet file is not a stall until the process's CPU time
says so.

Report status as what the log shows, not as "still running".

## What not to do

- **No `timeout` prefix.** A long run cannot be told apart from a hung one by elapsed time, so the
  bound only ever destroys good work, and the SIGTERM exit (143) reads as a real failure.
  Harness-side timeouts on a foreground call are a different thing and do not apply once the run
  is in tmux.
- **No `| tail` or `| tee` on the run itself.** A pipeline reports the last command's status, so a
  failed run exits 0, and `tail` buffers everything until exit, so there is no progress to read.
  Redirect to the file; `tail` the file.
- **No reattaching to check on it.** Attaching is for a person who means to type into the session.
  A `tail` on the log tells you the same thing without the risk of leaving the session in a state
  the run did not expect.

## Stopping a run

`tmux kill-session -t <name>` stops the shell, but anything the command spawned outside the
session's process group keeps going: a container, a remote job, a daemonised worker. Stop that
through its own tool, then confirm nothing is still writing to the tree (`git status` after a
pass that edits files in place).

## Over ssh

The same shape, with the script copied to the remote host first so that quoting stays sane:

```bash
ssh <host> 'cat > /var/tmp/<name>.sh' <<'EOF'
#!/bin/bash
date -Is
time <command>
echo "EXIT=$?"
date -Is
EOF
ssh <host> 'chmod +x /var/tmp/<name>.sh && tmux new-session -d -s <name> "/var/tmp/<name>.sh > /var/tmp/<name>.out 2>&1"'
ssh <host> 'tail -20 /var/tmp/<name>.out; tmux ls'
```

