---
name: cpp-iwyu
description: Run include-what-you-use over a large C++ tree and turn its output into a change that compiles and that a reviewer will accept. Use when running iwyu on a directory, applying its fixes, reviewing an iwyu diff, deciding whether an iwyu suggestion is wrong or the file is, adding `// IWYU pragma: keep`, `export`, `no_include` or `private`, when a pass adds a header to files that only instantiate a template, when deciding whether an export is needed, or when iwyu suggests `bits/...`, `ext/...` or vendor-internal headers, fails on an incomplete type, or adds `<format>` to files that never format. Covers how iwyu attributes uses inside templates and how to test a claim about it, which suggestions to override by hand and why, how iwyu spells a header in a pragma or mapping, the recurring traps, and how to verify the result.
---

# include-what-you-use in a large C++ tree

iwyu removes an include its file doesn't use and adds one for anything the file uses but gets only
through another header. **Most of a pass is correct, and a break it exposes usually means the
broken file was missing an include, not that iwyu was wrong.** Fix that file with a direct include,
the way iwyu would if it had processed it. Override iwyu by hand only in the cases below.


## Order and scope

- **Do the `.cpp` files first, then the headers.** A header pass can remove an include its `.cpp`
  was relying on; the `.cpp` pass adds it there first.
- **Scope it to the directory you own.** A pass widens a change fast.

## Overriding iwyu by hand

| iwyu says | Do | Why |
|---|---|---|
| remove an include used only in a template body, by a call that depends on the template parameter | keep it, with `// IWYU pragma: keep` | iwyu resolves a dependent call only at instantiation, and the header never instantiates it; the direct include is still what spares its callers (see `templates.md`) |
| remove the header that defines an inline member declared in another header | keep it, with `// IWYU pragma: keep` | iwyu credits the use to the declaring header, but an inline function needs its body in every file that uses it |
| add a heavy header to a header that only names the type by pointer, reference or forward declaration | keep the forward declaration and add `// IWYU pragma: no_include "heavy.h"` beside it, outside the include block a rewriter regenerates | a wrapper that passes `--no_fwd_decls` makes iwyu prefer the full include over the existing forward declaration |
| remove a header a test needs | let it; add the direct include to the test | the test was getting it indirectly |

**Template bodies: only dependent calls are invisible.** With a call whose argument depends on the
template parameter, iwyu removed the callee's header; hoisting the argument into a local so that the
call no longer depended on the parameter made iwyu keep it, with no pragma. So don't add `keep` to
every include used in a template: run iwyu report-only first, and add the pragma only where it
actually removes something needed. Restructuring code just to satisfy iwyu is not worth it; the
pragma is the conventional fix.

A `keep` pragma also stops every later pass from removing the include again, which is the main
reason to use it rather than restoring the include silently.

`// IWYU pragma: export` credits every file that includes the header, real uses included, so use it
only for an alias or facade header, or a header whose API hands callers another header's type.
**When a pass adds a header to files that only instantiate a library template, read
[templates.md](templates.md) before reaching for an export**: it has the attribution rules, the
reproduction in `repro/`, and how to prove which header is responsible. `// IWYU pragma: private,
include "public.h"` goes on an internal header. Project-wide remaps go in a mapping file (`.imp`),
not in pragmas.

## Spell a header the way iwyu spells it

iwyu picks quotes or brackets from the kind of search path that finds the header: `-I` gives
quotes, `-isystem` and the compiler's built-in directories give brackets. Pragmas (`no_include`,
`private, include`) and `.imp` entries are matched inside iwyu against its own spelling, so the
other form is **silently ignored**, with no warning. To check a spelling, read iwyu's raw output
before any wrapper rewrites it. The same rule explains `bits/...` and `ext/...` suggestions: a
build that puts the standard library on `-I` makes iwyu treat its internals as user headers. Move
it to `-isystem` rather than mapping every internal header.


## Traps that are iwyu's, not the tree's

| Symptom | Cause | Fix |
|---|---|---|
| a header fails with an incomplete type in an implicit destructor | iwyu generates every implicit member, so a class holding a container of a forward-declared type fails in the header alone | declare the destructor in the header, `= default` it in the `.cpp` |
| a header without a guard gets redefinitions | iwyu can make a file include it twice | add `#pragma once` |
| adds `<format>` to files that never format anything | libstdc++ 14's `<format>` forward-declares `std::vector`, so a use needing only the declaration (a `priority_queue`'s container argument, a `const&` parameter) is credited to it | a symbol mapping `std::vector` → `<vector>` in the `.imp` file |
| suggests a vendor-internal path such as `net/proto2/public/...` | the library's own header carries an internal `IWYU pragma` from its upstream build | a mapping entry to the public header |
| a pass adds a library header to files that never name it | a library template calls it with its parameter, and the template's header reaches it only indirectly, so iwyu charges the instantiating file | a direct include in that template's header, not an export; `templates.md` has the rules |


## Checking a pass

1. `git diff` touches only `#include` lines, blank lines and pragmas:
   `git diff | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)|^[+-]\s*(#include|$)'` prints nothing.
2. No `bits/`, `ext/` or vendor-internal header was added.
3. Apply the overrides above, then re-run iwyu report-only on the overridden files: it should
   say `Includes are correct`.
4. Build every configuration that compiles the touched files, test sources included: a test that
   only builds in one configuration is where a removed include surfaces.


## Writing it up

The commit is "run iwyu over X" plus the hand-overrides, named briefly. A test that needed a direct
include is part of the change, not an override; don't describe it as a correction to iwyu.
Prerequisite fixes (a destructor, a guard, a moved pragma) go in their own commits before the pass.

## Related

- Unused includes as a compile-time cost: `cpp-binary-size`.
