# How iwyu attributes uses inside templates, and how to test a claim about it

Every rule below was tested; the section after it is how. Each wrong assumption in the last
section cost a round of rework, so check a new claim the same way before building on it.

## The rules

**1. A dependent call is charged where the template is instantiated, unless the template's own file
directly includes the callee's declaration.** A call whose resolution depends on a template
parameter, such as `micro_tune_get<alternative_max_size<elem_t>>()` in `shmem_traits_base.h`,
can only be resolved at instantiation. iwyu then gives it to the file that defines the template
**only if that file directly `#include`s the header that declares the callee**. Otherwise every
file that instantiates the template is charged, e.g. `S3UserMgr.cpp` for a `ptl::vector<Foo>`.
This is the "special code that (usually) handles" case in iwyu's
[WhyIWYUIsDifficult.md](https://github.com/include-what-you-use/include-what-you-use/blob/master/docs/WhyIWYUIsDifficult.md#who-is-responsible-for-dependent-template-types);
issue #1989 tracks where it fails. Same on 0.24 and 0.27, and no flag changes it.

**2. Indirect does not count.** An include that reaches the declaration through an alias header
(`osenv/micro_tune.h`), through another header's export (`defs/base.h` exports `name_of.h`,
`static_cache.h`, `registry.h`) or transitively, leaves the instantiating file charged. So a
template header that says `#include <defs/base.h>` and calls `defs::name_of<T>()` leaks.

**3. A plain direct include in the template's file is enough.** No pragma is needed for rule 1. In
the plain-include test every header r/257620 touched stopped its charges once it included the
callee's header directly. So did the gap headers found later: `osenv/context.h` (`registry_get`),
`osenv/fiber_tools.h` and `osenv/failpoints.h` (`name_of`), `osenv/shmem_allocator.h`
(`registry_get`).

**4. A type the template names is not deferred.** `phantoms.h:208` names
`defs::flag_ptr<elem_t, ...>`; the class template is found when `phantoms.h` is parsed, so the use
is the header's own and no caller is charged. Only function calls that depend on the parameter
move to the caller.

**5. The implicit constructor and destructor of a template's base class are charged to the file
that constructs the object, and no include fixes it.** `List<X>` inherits
`alloc_static_named<List<X>>`; declaring a `List<X>` in a `.cpp` charges that `.cpp` with
`shmem_traits_base.h`. A direct include in `List.h` made no difference. An export on a header the
constructing file includes does cover it, which is why `ptl/*.h` and `containers.h` export
`shmem_traits_base.h`.

**6. An export credits every includer, real uses included.** That is its cost: a file that
genuinely calls `alloc_static_named` or `name_of` is credited through the export, and a later
change that drops the export suddenly exposes those uses. Use an export only for:
- an alias or facade header (`defs/narrow.h` for `alloy/base/narrow.h`);
- a header whose API hands callers a type they then use (`hash_any.h`'s `hash_any_begin()`
  returns `hash_accum` from `hash_any_base.h`, and callers apply `%` to it);
- rule 5, where nothing else works.
Do not use one to fix rule 1; a direct include does that without crediting anyone.

**7. A header-level pass removes the direct includes rule 3 depends on, wherever another include
exports the callee.** Run on the header itself, iwyu counts an export from any included header as
covering the callee, and suggests removing the direct include as redundant. For the instantiating
file that export does not count (rule 2), so removing it brings the callers' charges back. Measured
with the minimal set applied: iwyu would remove `static_cache.h` from `shmem.h`, `name_of.h` from
`shmem_traits_base.h`, `fiber_tools.h` and `failpoints.h` (all exported by `defs/base.h`),
`alloy/common/micro_tune.h` from `shmem_traits_base.h` (exported by `osenv/micro_tune.h`) and
`hash_any_base.h` from `phantoms.h` (exported by alloy's `hash_any.h`). iwyu also never sees some
calls at all (`run_and_dispose_opt` in `svc/grpc_svc.h`). Each of those needs
`// IWYU pragma: keep`, which pins the line without crediting anyone. **Check before adding the
direct include, not after:** run iwyu report-only on the header with the change applied, and add
`keep` exactly where it would remove one. A `keep` iwyu doesn't need hides the include if it ever
stops being used.

**8. A `.cpp` is not credited with its own header's includes**, even with
`// IWYU pragma: associated`.

## How to test a claim

**Reproduce the policy outside the real tree first.** `repro/run.sh` builds four variants of a tiny
`ptl::vector`-like setup (alias, transitive, direct, export) and runs an iwyu docker image on each.
Expected output: alias and transitive name `tune.h`; direct and export print `has correct`. Pass
another image and command to try another iwyu version. The setup needs a real `std::vector` with a
custom allocator: a simpler template did not trigger the charge.

**To find out whether an export is needed, remove it and look.** Start from a tree a pass has
already settled, turn the candidate exports into plain includes in the working tree, rerun the
fixpoint pass, and diff against the settled tree. Whatever comes back is what the exports were
covering. Remove them all at once: that answers each one, and a symbol that comes back can then be
traced to its real source. Judge **each export separately** from that diff; a test that fails
overall still shows which exports did nothing.

**Trace every charge to its source before acting on it.** Report-only runs with reasons:
- `--update_comments` (plus `-Xiwyu --max_line_length=4000`) on the iwyu command line gives a
  `// for X` reason per include. Add them temporarily where `run_iwyu.py` builds
  `command_tokenized`, and restore the file afterwards.
- `-Xiwyu --verbose=7` logs every use as `Marked full-info use of decl ... at FILE:LINE`. A use
  recorded at an S3 line that names no such symbol comes from a template: the nearest preceding
  `(N in tpl) [ FunctionCall ]` line names the template and its header.

**Run iwyu on the headers alone** (`--compile-as <a .cpp that includes it>`) to see what it asks of
the template's own file, which is what rule 3 needs.

**Keep the tree honest.** A pass rewrites files: back up the index (`git write-tree`) before an
experiment and restore with `git restore --source=<tree> --staged --worktree`. `run_iwyu.py`
refuses to rewrite a file with unstaged changes, so a multi-round pass must stage between rounds.

## Assumptions that turned out wrong

| Assumed | Actually | How we found out |
|---|---|---|
| iwyu checks a dependent call only against the instantiating file's includes | the template's file gets it if it includes the callee directly | the `direct` reproduction |
| every hop of a header chain needs an export | a direct include in the template's file is enough | the plain-include S3 pass |
| upgrading iwyu fixes the charge | 0.27 behaves exactly like 0.24 | built 0.27, ran the reproduction |
| "S3 files call `name_of` themselves" | they don't: `grep -w name_of` matched the `#include <alloy/common/name_of.h>` lines a pass had just added | rerun the grep on the committed tree, then the verbose trace |
| iwyu dropped a `// IWYU pragma: keep` include | `run_iwyu.py` broke the pragma (`//IWYU`, no space), and the next round removed the include | iwyu's full list still had the include; replayed the wrapper's rewrite; fixed in the wrapper since |
| an export that fixed something is needed | most were redundant once their file included the callee directly | removed them all at once and diffed |
| one of three `registry.h` exports covers `S3Mgr.cpp` | none was the source: `shmem_allocator.h` and `context.h` were | verbose trace of the remaining charges |
| a direct include iwyu asked for in a fresh-slate run is safe as a plain include | only while nothing else exports the callee; once an export exists, iwyu calls it redundant | report-only iwyu on each header with the final set applied |
| the S3 files charged `shmem_traits_base.h` were only instantiating templates | all 20 use it: they name `alloc_static_named` or `jumbo`, or construct their own class's `alloc_static_named` base | `// for X` reasons, then grep for the reason's symbol, not the one expected |
