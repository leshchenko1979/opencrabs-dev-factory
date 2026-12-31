# Open Questions — install note

**Audience:** someone standing up the Open Questions register on their own OpenCrabs instance.
**Date:** 2026-10-02 (revised 2026-12-30) · **Tool version:** 2.0.0

---

## What this is

A register where an agent parks the decisions it is blocked on, renders them as a page you can
open in a browser, and receives your answers back into the asking agent session.

You need three things: **the two tool files**, **a Node build directory**, and — only if you want
an *agent* to call it as a tool — **the bridge + one config entry**. There is no pip package and
no installer.

---

## 1. Where the code is

**This repository no longer carries the Open Questions register.** It was REMOVED on
**2026-12-30** by owner ruling: the register belongs **only** in the meta-factory.

| what | where it lives now |
|---|---|
| canonical source of truth | `TEMPLATE/tools/questions` in the private meta-factory repository |
| on the reference host | `/root/agent-factories/TEMPLATE/tools/questions` |
| the page renderer | `questions-render.mjs`, **beside the CLI** |
| the renderer's dependency manifest | `questions-render.package.json`, **beside the CLI** |
| the agent bridge (`oc_questions` dynamic tool) | the host's own `oc-questions` install (`resolve_cli()` finds the CLI) |

This factory used to vendor a copy under `tools/state/` — with a deployment rename to
`oc-questions` and a delta manifest enforced by `tools/audit/oc-vendor-drift`. All of it went with
the removal: `tools/state/oc-questions`, `tools/state/oc-questions-render.mjs`,
`tools/state/oc-questions-render.package.json`, the stale bridge copy
`tools/state/oc_questions_tool.py`, and the two `vendor-manifest.json` entries. `tools/docs/vendor-manifest.json`
now declares an empty vendor list, which is a declaration, not a malformed manifest.

If you are standing up a register of your own, take the three files from the meta-factory
(`TEMPLATE/tools/questions`, `TEMPLATE/tools/questions-render.mjs`,
`TEMPLATE/tools/questions-render.package.json`) and keep them **in one directory**: the CLI looks
for the renderer *beside itself* by deriving the name, and for the dependency manifest beside the
renderer the same way.

The executable bit is **load-bearing, not cosmetic**: the tool's own selftest re-executes the CLI
as a subprocess for its concurrency leg, and the answer backend can invoke it directly.

---

## 2. Requirements

- **Linux**, **Python 3** (standard library only — nothing to `pip install`)
- **Node.js + npm** (tested on Node `v22.22.3`, npm `10.9.8`) — the page renderer needs them
- An **OpenCrabs profile directory** — the tool derives its own state paths from your profile
  home, so no paths need configuring to get started

---

## 3. The renderer's Node dependencies

The CLI copies the renderer into a **build directory** and runs it there, because ESM resolves a
bare import from the *importing file's* own location. So `node_modules` must live in that build
directory — **not** beside the CLI.

You do **not** write the manifest by hand: the tool copies `questions-render.package.json` into
the build directory as `package.json` (replacing it whenever the bytes differ), which is what makes
the build directory the place `npm install` must run. One step:

```bash
BUILD=~/.opencrabs/profiles/${OC_PROFILE:-ops}/questions/build
mkdir -p "$BUILD" && (cd "$BUILD" && npm install)
```

> **This is the step people skip, and skipping it produces a silent half-install.** The CLI
> registers questions happily and publishes nothing, because every render exits non-zero for want
> of a module. Nothing warns you: the render fault is reported as a *reason*, and the last good
> page keeps serving. If your page never appears, check this step first — the render reason names
> `npm install` and the exact directory to run it in.

---

## 4. Verify

With the CLI at `$DEST/questions` (or wherever the meta-factory put it):

```bash
"$DEST/questions" selftest   # scratch store; store, concurrency, renderer, refusal paths
"$DEST/questions" lint       # store + configuration sanity
"$DEST/questions" --help     # the full verb surface
```

The selftest needs `node` and the `node_modules` from step 3 to pass.

---

## 5. Configuration — the parts that are OURS, not yours

Everything has a working default off your own profile home. The first two default to the values
of the instance this tool was extracted from, so **you must change them**:

| variable | default | set it to |
|---|---|---|
| `OC_QUESTIONS_BASE_URL` | `https://questions.l1979.ru` | **your own origin** — otherwise the page URLs it hands out point at someone else's host |
| `OC_QUESTIONS_TRACKER` | `leshchenko1979/opencrabs-dev-factory` | your own issue tracker, `owner/repo` — used by the mechanical-closure check |
| `OC_QUESTIONS_DIR` | `<profile home>/questions` | only if you want the store elsewhere |
| `OC_QUESTIONS_RENDER_DIR` | `<store>/build` | only if you want the build elsewhere |
| `OC_QUESTIONS_DB` | `<profile home>/opencrabs.db` | usually leave alone — it already points at your own instance |
| `OC_QUESTIONS_SKILL_ROOT` | a path on the author's box | **where you unpacked the meta-factory tree** — the bridge searches it for the CLI |
| `OC_FLEET_MANIFEST` | none — see the cross-factory note below | your `registry/fleet.json` — the cross-factory registration gate reads each factory's declared `chat_id` from it |

`OC_QUESTIONS_DB` matters because the tool resolves a lane's **display name** from the live
session binding in that database, never from a value the caller supplies.

### The cross-factory registration gate (#309)

`ask --factory <KEY>` refuses a session whose own chat binding belongs to a **different** factory.
A lane display name is not unique across a fleet — four factories each run a "Triage" — so an
unqualified name would file the question under one factory's lane and deliver the answer to
another's chat.

The gate compares the asking session's `chat_id` in your instance's database against the
**declared** `chat_id` in a *fleet manifest*: a JSON `registry/fleet.json` listing each factory
with its `chat_id`. The tool looks for it at `$OC_FLEET_MANIFEST` first, then beside itself and up
to six parent directories (`<dir>/registry/fleet.json`), and finally at
`<profile home>/fleet.json`. `--allow-foreign "<reason>"` registers a question across factories
deliberately, stamping the reason on it.

**With no manifest the gate is INERT and says so on stderr** — it does not refuse. A set name the
manifest does not declare is likewise INERT, because a set is minted on demand (`ask --factory
<new>` creates one), so an undeclared name is a NEW set, not another factory's. Running a single
factory, you can ignore this; running several, point one of those paths at your manifest.

---

## 6. Letting an agent call it

Running it from the shell needs nothing more than the CLI and step 3. To let an **agent** call it,
register the `oc_questions` dynamic tool in your profile's `tools.toml` — the bridge entry lives
with the host's own `oc-questions` install, not in this repository. The example entry
`tools/state/tools.toml.example` here still shows the shape, repointed at the meta-factory's paths
(the bridge it used to name, `tools/state/oc_questions_tool.py`, was removed with the vendored copy
on 2026-12-30).

The bridge builds a strict argv and calls the CLI with an argument list — **no shell is involved**,
so no caller-supplied value is ever interpolated into a command line. The asking session is read
from the environment (`OPENCRABS_SESSION_ID`), so the return address cannot be typed wrong.

---

## 7. Serving the page — separate from the tool

The tool writes the page **locally**, into `<store>/pages/<slug>/`. Making it reachable on the
internet is your own infrastructure, and the tool does not do it.

For reference, the author's arrangement is three pieces: a systemd `.path` unit watching the
store, a oneshot `.service` that rsyncs the pages to a small host, and a web server serving them.
**Without any of that, everything still works** — you just open the page from disk.

Two things about that arrangement are worth copying if you want answers to come back to the
asking session: the mirror carries the **page tree only** (the `echo` block in each page's meta
already names the lane and question titles, so the public host never needs a copy of the
register), and the answer backend runs the register CLI back on the agent host over ssh with
`--notify`, so **one submission costs one ssh round trip**. `tools/docs/OPEN-QUESTIONS-ARCHITECTURE.md`
covers that return path in full.

---

## 8. Bounds — read before you redistribute

- **htmx is fetched from unpkg at publish time** and vendored into the slug directory. With no
  network the page degrades to a plain form: it still works, it just loses the inline swap.
- **Delivery is best-effort and single-shot.** The answer is recorded first, then delivered to the
  asking session. If that delivery fails the answer is still safe and still visible in the
  register — but the lane is not woken. The tool records the outcome per question; nothing retries
  automatically.
- **Nothing tells you your copy is stale.** Re-pull from the meta-factory when you want the fixes.
- **The governing contract is not in this repository.** The canon is `docs/instruments/open-questions.md`
  inside the meta-factory repository. `tools/docs/RC-CONTRACT.md` here no longer carries an
  `oc-questions` row — the tool left this tree on 2026-12-30 — and the retired-name table there
  records where it went, so this factory's own exit codes and conventions remain readable without
  the tool being present.
