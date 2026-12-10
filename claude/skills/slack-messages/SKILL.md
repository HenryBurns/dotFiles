---
name: slack-messages
description: How Henry wants Slack messages shaped when Claude sends one on his behalf - a short top-level message with the details in a thread reply under it, sent as drafts so there's no "Sent using Claude" footer, and formatted for what Slack actually renders (mrkdwn, no tables or headers in drafts). Use whenever sending, drafting or scheduling a Slack message or DM with the Slack MCP tools (slack_send_message, slack_send_message_draft, slack_schedule_message), when a table or heading came out garbled in Slack, or when asked to remove the Claude attribution, alongside the plugin's slack:slack-messaging skill.
---

# Slack messages: brief on top, detail in the thread

Messages go out under Henry's name, and most readers see only the notification or the first line.
**Every message is two parts:**

1. **The top-level message is one or two sentences**: what this is and where to find it. A link,
   an ask, or a status, enough to act on without opening anything.
2. **Everything else goes in a thread reply to that message**: the code, the reasoning,
   corrections, caveats, and how to reproduce. It should be there for whoever wants to dig in, never
   required reading.

Send the top-level message first, then post the detail with `thread_ts` set to the `message_ts` it
returned. Never put both in one message.

## Example

Henry's own rewrite of a message Claude sent as a single block, handing a colleague a fix to compare
with their draft. The top level became one line:

> Here's the experiment I mentioned, pushed so you can compare it with your draft:
> `<branch>` (`<sha>`, one file, `<file>`).

and the code snippet, a second class that needed the same change, a correction to the ticket, the
untested caveat with its reproduce command, and "it's yours to take" all moved into one reply under
it.

## What stays in the top-level message

- the link, branch, review or ticket the message is about
- the one thing being asked or offered
- a status that changes what the reader does ("untested", "merged", "blocked on X") **only if it
  changes what they do next**; otherwise it goes in the thread too

Anything with a code block, a list, or a second paragraph belongs in the thread.

## Sending: drafts, not sends

- A message sent with `slack_send_message` carries a "*Sent using* @Claude" footer that can't be
  turned off. Use `slack_send_message_draft` instead. Henry sends the draft from his own client, and
  it goes out as him with no footer.
- Only one draft per conversation (`attached_draft_exists`), and no tool edits or deletes one. To
  change a draft, give Henry the text to paste, or ask him to delete it so it can be recreated.
- A thread reply needs the parent's `ts`, so draft the top-level message first. After Henry sends
  it, read the channel for its `ts` and draft the reply with `thread_ts`.
- Before drafting into an existing DM, read its recent history. An earlier message may already
  answer or contradict the draft.

## Formatting: Slack is not Markdown

Slack's native format is **mrkdwn**
([docs.slack.dev/messaging/formatting-message-text](https://docs.slack.dev/messaging/formatting-message-text)),
"inspired by markdown, but uses different rules":

| Style | mrkdwn |
|---|---|
| Bold / italic / strike | `*bold*` (single asterisks), `_italic_`, `~strike~` |
| Code | `` `inline` ``, ```` ```block``` ```` |
| Quote | `>` at the start of each line |
| Link | `<https://url|text>`; bare URLs auto-link, but break on spaces |
| Lists | **No list syntax.** Lines that start with `- ` or `•` are just text |
| Escaping | Only `&` `<` `>` are special (`&amp;` `&lt;` `&gt;`) |

The page doesn't mention headers, tables, nested lists or inline images at all; treat them as
unsupported in message text.

The MCP message tools take **standard Markdown** and convert it, so write `**bold**`, not
`*bold*`. What survives the conversion differs by tool:

- `slack_send_message` documents tables, headers and code blocks as supported.
- `slack_send_message_draft` documents only bold, italic, code, strike, quotes, lists, links and
  code blocks. **Tables and headers are not in that list.** A table in a draft did not render
  (2026-12-07).

So for drafts, and anything Henry will send himself: no tables and no `#` headers. Use a bold label
per section, and turn table rows into short bulleted items ("Shipping FB: **no.** ...").

## Related

- Formatting syntax for the MCP message tools (bold, code blocks, links): `slack:slack-messaging`.
- Messages go out under Henry's name: confirm before sending unless he asked for it to be sent.
