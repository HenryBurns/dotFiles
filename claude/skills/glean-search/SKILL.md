---
name: glean-search
description: Search a company's internal knowledge (Confluence, Jira, Slack, Google Drive, mail, GitHub) with the Glean MCP. Use when you do not know how an internal process, tool, validator, field, acronym or release name works and the repo cannot tell you; when a wiki page, owner, decision or chat thread would answer the question; when looking for prior discussion of a symbol, a ticket or a review; or before guessing at internal behaviour or asking the user something the company has already written down. Covers when Glean is the wrong tool, how to phrase a keyword query, its token cost, how to read its results critically, the filters, and the OAuth re-auth dance for a local Glean MCP whose callback lands on the wrong machine.
---

# Searching internal knowledge with Glean

**If you cannot work out how something internal works, search Glean before you guess and before you
ask the user.** Most of what feels like tribal knowledge is written down somewhere — a wiki page, a
ticket comment, a chat thread, a design doc — and Glean indexes all of it. Asking the user to
explain something the company documented is a worse outcome than one search.

Glean is permission-filtered, so empty results can mean "you cannot see it", not "it does not
exist". Everything it returns is **internal and confidential** — never forward it to an external
service.

## When it is the right tool

| Question shape | Why Glean |
|---|---|
| "What does *X* mean / how does *X* work here?" — a process, a validator, a field, a queue, a bot | wiki and drive design docs |
| "Why is it done this way?" | design docs and the comment threads under them |
| "Who owns this / who do I ask?" | page owners, ticket assignees, chat |
| "Has anyone hit this before?" | ticket full text **including comments** |
| "What happened to this commit / did it get reviewed?" | the mail connector indexes review-tool notifications |
| Release names, branch policy, merge status semantics | the engineering wiki spaces |

## When it is the wrong tool

**Your source repo is probably not in Glean's index.** Check once with a symbol you know exists:
if the search returns tickets and mail but no source, the repo is not indexed, and for anything in
the working tree — a symbol, a call site, a config, a test — `git grep` / `git log` is the tool.
Glean is not a code search, and its keyword matcher will happily match an identifier against
ordinary English and return something confidently irrelevant.

The useful inversion: searching an **identifier** finds the *discussion* of it — who filed a bug
about that function, which review touched it — which no local tool can give you.


## Writing the query

It is a **keyword** engine. Short and discriminative wins; stuffing loses. A query that names every
right concept still buries the answer, because every extra term pulls in documents that match
*some* of it. Query the thing, not a description of the thing.

- No boolean operators, no quotes unless you want a literal phrase, no full sentences.
- Do not add synonyms "to be safe" — each one dilutes.
- If a result looks close, re-run with terms lifted from **its** title. That converges faster than
  reformulating from scratch.


## It is expensive — budget it

Glean returns near-complete documents; a five-result search can be tens of thousands of tokens
(`~100% of document shown above` appears routinely on long wiki pages).

- **Start at `num_results: 3`.** Raise it only after a search proves the topic is indexed but the
  ranking is off.
- Use `read_document` for the full text of one specific hit, not as a way to get more hits.
- Prefer one well-aimed search over three broad ones.

## Reading the results critically

**Check the product.** Sibling products often share a ticket tracker and a wiki, and a page for the
other one describes a *different* workflow with the same field names. Read the title prefix and
the space before trusting a page.

**Check the date, and expect superseded pages to still be live.** A page that opens with "this
page is out of date" can still rank third. Most do not announce it that clearly. Read the
`Updated` field on every hit before you rely on it.

**The answer is often not the top hit.** The mechanism behind a workflow rule can sit at rank 4–5,
in a legacy space, on a page with an unhelpful title. Scan past the plausible titles.

**A wiki describes intent; only a run describes behaviour.** When a doc and a measurement
disagree, the measurement governs, and the disagreement is worth writing into the relevant skill.


## Filters worth knowing

```
app:        confluence | jira | slack | gdrive | github | gmailnative | ...
from:       updated/commented/created by a person   ("me", "myteam")
owner:      created by a person
updated:    past_week | past_month | ...     after: / before: YYYY-MM-DD
```

Only apply a date filter when the user actually framed the question in time. `sort_by_recency` is
high-risk — it discards relevance ranking entirely, so reserve it for a genuine "what is the latest"
and never use it to fish for more results.

## Auth

Two registrations can coexist: a **claude.ai connector** (tools named `mcp__claude_ai_Glean__*`,
authorized in claude.ai connector settings) and a **local MCP entry** in `~/.claude.json`
(`type: http`, URL `https://<backend>/mcp/<server-name>`). Claude cannot complete either OAuth flow
unaided; what it can do is set the re-auth up.

Re-authenticating the local one, when its OAuth callback shows `ERR_CONNECTION_REFUSED`:

- The entry can vanish from `~/.claude.json`. Re-add it with
  `claude mcp add --scope user --transport http Glean <url>`; `claude mcp get Glean` then says
  `Needs authentication`. An unauthenticated POST to the URL answers 401, and
  `/.well-known/oauth-protected-resource/mcp/<server-name>` lists the `mcp` scope.
- When Claude Code runs on a remote machine, the callback listener runs on **that** machine's
  loopback, but the browser is local, so the redirect to `http://localhost:PORT/callback` is
  refused. Race-free route: `/mcp` → Glean → Authenticate prints the auth URL; read `PORT` out of
  its `redirect_uri=`, forward that port (the VS Code PORTS panel does it), then open the URL.
  Fallback: open the URL, then from the remote machine
  `curl -sS -i 'http://localhost:PORT/callback?code=...&state=...'` (single quotes, the URL has
  `&`); expect HTTP 200. Codes expire in under a minute and only the newest attempt's URL works.
- **Grant `offline_access` on the consent page.** Without it there is no refresh token and the
  access token hard-expires; with it `scope` reads `mcp offline_access` and Claude Code renews
  silently. Verify in `~/.claude/.credentials.json` under `mcpOAuth/Glean|<hash>`: `refreshToken`
  present, `expiresAt` set.

