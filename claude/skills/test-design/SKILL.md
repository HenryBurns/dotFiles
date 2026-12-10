---
name: test-design
description: Design tests a reviewer can read - who the parties are, what the test body shows, how simple a fake should be, which inputs deserve a case, and when two tests should be one. Use when writing or restructuring a unit, integration or end-to-end test in any language, when a reviewer says a test is hard to understand, asks why a fixture or helper is needed, or questions whether a case can happen, when a test needs a fake peer, server or port owner, or after finishing a series of tests.
---

# Test design

Language- and tool-independent. A test is read far more often than it is written, mostly by a
reviewer deciding whether it proves the change, and later by someone working out why it failed.
Design for that reader: they should see what is being claimed and how it is checked without having
to rebuild the machinery in their head.

## Name the parties, and give each one owner

Most interesting tests involve several parties: a client, the component under test, and whatever
stands in for its peers. **Say who they are**, in a comment or in the names, and **keep each one's
logic in one place**: a fake server is one function or object, not behaviour spread across helpers
the test body calls in turn.

The tell that this is missing is a helper whose owner a reader cannot name. A helper extracted only
to shorten the test body, with no party it belongs to, makes the test harder to follow, not easier.
Extract a helper when it is clearly one party's behaviour, or when several tests genuinely share it.

## The test body shows only what is under test

Collaborators run in the background: a fake peer runs as its own thread or fixture, started before
the test acts and stopped after. The body then reads as **set up, act, verify** for the one party
the test is about. If a reader has to trace a back-and-forth between the body and a fake to see
what is being asserted, move the fake's side out of the body.

## Use the simplest fake that tests the claim

A fake should be just enough to stage the case. A client test needs a server that checks the bytes
the client sent and answers with a canned reply, good or bad. It does not need a model of the whole
system behind the server. Every piece of fake machinery is something the reader has to understand
and the next change has to keep working.

When one heavier fixture already exists, it is tempting to reuse it for every test. Reuse it only
where the test needs what it adds.

## Lay tests out like the code under test

If the code divides into parts (client and server, encode and decode, the fast path and the
fallback), divide the tests the same way, under the same headings. A reader moving between the code
and its tests should find each part's tests where they expect them.

## Test only inputs that can happen

A case for an input the caller cannot produce is noise: it costs reading time and implies a
contract that does not exist. Before adding one, ask who could send it.

- **Our own peer sends it only if our peer is broken.** Usually one test that the receiver fails
  loudly is enough, not a case per malformed variant.
- **An external or untrusted peer can send it.** Then it is a real input and deserves a case.
- **The type or the API already rules it out.** No test.

Byte-level and protocol edge cases belong in unit tests. An integration test checks what real
components do together; a fake client is fine there, as long as the assertion is on a response
only the real components could produce.

## Set up only what the test needs

Every line of setup is a claim that the test depends on it. Leave out configuration the code does
not read, permissions it does not check, and especially setup for code that is about to be removed:
it will outlive the code and puzzle the next reader.

## Comment the main test once

Pick the one test that walks the whole exchange and comment its steps: which party does what, in
order. The variants after it (a bad reply, a timeout, a second connection) then need no walkthrough
of their own; a name saying what differs is enough.

Comments elsewhere follow `code-comments`: say why, not what.

## Make waits short

A test that exercises a timeout overrides the production value with a short one; it never sits out
a multi-second production default. Waiting for an event uses the event (a channel, a condition, a
state change), not a sleep sized to be long enough on a slow machine.

## After a series: read the tests as a set

When a commit or series is done, read every test it added side by side. Two tests that share their
fakes and differ only in the layer they enter at are usually one test, driven through the real
entry point. The tells:

- a comment, or a review reply, explaining how one test differs from another;
- a test calling an internal function when a public entry point could stage the same case;
- a test added to answer a review comment, written looking at one test only.

Do not merge when it loses coverage (a failure that can only be staged through an internal, or an
assertion on state no peer can observe). When it could go either way, lay out the pros and cons and
let the author choose.

## Before sending tests for review

- Can a reader name every party, and where each one's logic lives?
- Does each test body read as set up, act, verify?
- Is every fake as simple as its test allows?
- Can every tested input actually happen?
- Is every line of setup needed?
- Is the main test's walkthrough commented, and nothing else over-explained?
- Do timeouts and waits run in milliseconds, not seconds?

## Related

- `code-comments`: what a comment in a test should say.
- `code-review-practice`: answering a reviewer's comments on tests.
