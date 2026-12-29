---
name: jira-formatting
description: Format text for the Jira MCP tools so it does not come out mangled. Use whenever writing or editing a Jira comment, issue description, or any other Jira field body - jira_add_comment, jira_edit_comment, jira_create_issue, jira_update_issue. Covers which Markdown survives the conversion, why identifiers with underscores get corrupted, and the safe subset to write in.
---

# Writing Jira bodies that survive

The Jira MCP tools take **Markdown** and convert it on the way in. The conversion is lossy in
specific, repeatable ways, and **the damage is stored in Jira** - it is not a display artifact of
the tool echoing your text back. Re-reading the comment afterwards returns the same corruption.

Everything below was measured against one Jira MCP server (the `jira_*` tool family, mcp-atlassian
style) talking to a Jira Server / Data Center instance. Another server or Jira Cloud may convert
differently; the verify-after-posting step at the end is how to find out.

## The one rule that matters

**Wrap every identifier in backticks.** Anything inside a code span survives verbatim. Anything
outside it that contains `_` or `*` is liable to be rewritten.

Observed in a single comment, same token both ways:

| Written | Stored |
|---|---|
| `` `UINT64_MAX` `` (backticked) | `UINT64_MAX` — intact |
| `UINT64_MAX` (bare) | `UINT64\_MAX` |
| `num_link/num_children` (bare) | `num\*link/num\*children` |

That last one is the nasty case: the underscores did not merely get escaped, they came out as
**asterisks**. A reader sees a different identifier than the one you meant. In prose about code -
which is most Jira comments worth writing - that is a correctness problem, not a cosmetic one.

## What survives, what does not

| Construct | Result |
|---|---|
| `` `code span` `` | ✅ verbatim, including `_` and `*` |
| ```` ``` ```` fenced block | ⚠️ content survives, but it renders as a Java-highlighted `{code}` panel and breaks a numbered list it sits in; for log lines use the REST route below |
| `-` bullet list | ✅ |
| Plain prose, no metacharacters | ✅ |
| `*italic*` | ❌ stored as literal `\*italic\*` |
| `**bold**` | ❌ stored as `\*\*bold\*` — asymmetric, so it cannot even be undone by eye |
| Bare `snake_case` | ❌ `snake\_case` or `snake*case` |
| Jira wiki markup (`{noformat}`, `h2.`, `{code}`) | ❌ through the MCP: the markers pass through but the text between them is converted as prose, so `<T>` becomes `[T]` and `char*` becomes `char_`. Fine, and preferred, through the REST API (see the log-blocks section) |
| `#` numbered list (Jira syntax) | ❌ stored literally as `#`; use `1.` `2.` instead |
| `1.` `2.` `3.` numbered list | ⚠️ renumbered to all `1.` — Jira renders it right, but the stored text reads oddly |
| Bare `~` (as in `~1950` for "about") | ❌ **silently deleted** — `Envelope.cpp ~1950` becomes `Envelope.cpp 1950`, which now reads as an exact line number |
| Bare `<angle brackets>` | ❌ read as a link — `kit.get<gateway_client>()` stores as `kit.get[gateway_client]()`, so C++ template arguments and generic types are silently rewritten |

## Length: a description is a summary, not the investigation

Formatting is not the only way a Jira body goes wrong. Bug descriptions are **short** — what is
broken, what fixes it, what still needs doing. The detailed analysis already lives in the triage
ticket's comments, the review, or the linked design doc; restating it makes the ticket worse, not
more thorough.

Target four short paragraphs or fewer for a bug, and prefer naming a fact over explaining it: *"the
expected model disagrees with the parser"* rather than a paragraph deriving why. If a reader needs
the derivation, they open the link.

The same failure mode shows up in commit messages and code comments; `commit-messages` and
`code-comments` carry the sizing rule.

## Investigation comments: evidence first, guesses labelled

A comment reporting what an investigation found is read by people deciding what to do next, so it
has to separate what the logs show from what we think they mean.

- **Lead with what the system was observed doing**, and back each claim with the log lines that
  show it. Quote them verbatim in a fenced block, with the file they came from
  (`service.log-2026102915.zst`, which node). Never paraphrase or reconstruct a line, and never
  quote one you have trimmed: re-fetch it whole.
- **The test is simple: if a log line was used to reach a conclusion, that line is in the
  update.** A conclusion stated without its line reads as opinion, and the next person has to redo
  the search to check it.
- **Say where the logs came from**: the path, so a reader can open them. Do check they belong to the
  ticket's system, but keep that check out of the comment. It's how you got there, not something the
  reader needs.
- **A guess must read as a guess.** Inference, likely causes and anything not directly logged get
  "likely", "consistent with", "we think", or a separate "Not yet known" list. Write "possibly"
  rather than "this is because".
- **Don't repeat a number you did not measure.** A figure from the ticket description or another
  comment is attributed to its source, or left out.
- **Name the gaps.** Say what was checked once rather than across the window, and what you could not
  see. A reader can only weigh evidence they know the extent of.
- **Draft, then hand it back.** Comments go out under the user's name; post only when asked.

## Log blocks: post wiki markup through the REST API, not the MCP

The MCP converts Markdown to Jira wiki on the way in and wiki back to Markdown on the way out.
The body a tool returns is not necessarily the stored text.

| Written via | Stored / rendered |
|---|---|
| MCP, ```` ``` ```` fences | `{code}` panels with **Java syntax highlighting** over log text (`const`, `long`, `bool` bolded), and a `1.` list with fences between its items split into one `<ol>` per item, each restarting at 1 |
| MCP, `{noformat}` typed in the Markdown | treated as prose: inside the block `<T>` became `[T]`, `char*` became `char_`, every log line corrupted |
| REST `PUT /rest/api/2/issue/<key>/comment/<id>` with a wiki-markup body | byte-identical storage, 13 plain `preformatted` panels, `{{x}}` as monospace, `*x*` as bold, `#` as one numbered list |

So for any comment that carries log lines, skip the MCP and write Jira wiki markup directly:
`{noformat}` around each block, `{{identifier}}` inline, `*heading*` for emphasis, `-` and `#`
for lists. Nothing inside `{noformat}` needs escaping. The token is the same one the MCP uses
(`mcpServers.jira-server.env` in `~/.claude.json`, or `JIRA_PERSONAL_TOKEN`); build the JSON
body with `json.dumps` from a file rather than quoting it in the shell, and `POST` to
`/rest/api/2/issue/<key>/comment` for a new comment. Verify with `?expand=renderedBody`: count
`preformatted panel` against the number of blocks, confirm `code panel` is zero, and compare
the stored `body` to the file. Only the MCP edit tool was used for the first two versions; the
REST route fixed it in one write.

## The safe subset

Everything below is for bodies that do go through the MCP. Write them using only:

- plain sentences
- backticks around **every** identifier, path, flag, and code fragment
- ` ``` ` fenced blocks for output and code
- `-` for bullets, `1.` for numbered lists
- **no** `*` or `_` emphasis anywhere
- **no** bare `~` — write "about line 1950" or backtick it, or the approximation silently becomes a
  precise-looking claim

For a heading, write a short plain sentence ending in a colon rather than reaching for emphasis or
`h2.`. Losing bold is a small price; a silently renamed identifier is not.

## Verify after posting

The tools return the stored body. **Read it back** - grep the result for `\*` and `\_`:

```
grep -oE '\\\\[*_][A-Za-z_*]*' <the returned body>
```

Any hit means something got rewritten. `jira_edit_comment` fixes a comment in place, so this is
cheap to correct - but only if you look.

