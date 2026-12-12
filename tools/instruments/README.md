# tools/instruments/

Corpus-agnostic analysis tools. **Not** fleet tools.

`tools/` is the `oc-*` fleet's namespace: tools that operate on this factory's
repos, ledger, crons and deploy chain. An instrument that reviews an arbitrary
*corpus* — any directory of markdown, any law set, any repo — is a different kind
of thing and belongs here instead.

Same rule as `tools/archive/`: the directory says what the artefact IS.

Declared in `SKILL.md` §Canonical tooling (v0.4.254).

## Contents

| Instrument | Answers |
|---|---|
| `oc-ontology-coverage` | is every term in the ship ontology actually implemented? |
| `oc-skill-lint` | do agent-facing markdown files obey the mechanical rules `writing-for-agents` states? |

### oc-skill-lint

Nine checks, each computable from bytes on disk, each selectable with `--check`:

`cap` · `frontmatter` · `pointers` · `xref` · `dup` · `preload` · `sediment` · `markers` · `heads`

Every one was previously applied by hand and by memory, which is the
"prose asking a reader to run a function" defect `writing-for-agents` names. Two
found real rot on their first run: three dangling `rule N` citations (10, 24, 25)
and 76 stale pre-images 173 days old.

`--retired 10,17,24,25` suppresses numbers the rules doc DECLARES retired. Without
it the tool cries wolf on a correct declaration and gets ignored, which is worse
than not running it.

`sediment` reports FRESH pre-images separately and never fails on them: a `.bak`
written seconds ago is a peer lane mid-edit, and deleting it would be the
destructive act, not the cure.

`heads` only inspects `--rules-doc`. Applied to arbitrary markdown it reports every
list that starts above 1 as a "gap" — a false-positive class that makes a linter
ignorable.
