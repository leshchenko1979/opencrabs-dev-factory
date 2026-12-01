"""`oc-harvest-census`'s engine is an IMPORTABLE MODULE, not a stdin heredoc (#294).

THE DEFECT
    ``run_engine()`` piped 3,327 lines of Python through ``python3 -``::

        run_engine() { python3 - "$@" <<'OCPY'
          ... 3,327 lines ...
        OCPY
        }

    CPython cannot write a ``.pyc`` for a script read from stdin, so every one
    of the selftest's 117 ``run_engine`` calls re-compiled all 3,327 lines.
    Measured on this box: 117.0 ms/call for ``python3 -`` (start + compile)
    against 93.1 ms/call for a warm ``.pyc`` (~24 ms/call, ~2.8 s over the leg).

THE PRIZE, WHICH IS NOT THE COMPILE
    The engine was a SCRIPT: ~50 top-level executable statements and no
    ``if __name__ == "__main__"`` guard. Importing it therefore RAN the tool —
    it read ``sys.argv[1]`` and died ``SystemExit(3)``. That is what made one
    interpreter fork per call unavoidable instead of one import plus N
    in-process calls, and it is the thing this module pins.

WHAT IS PINNED HERE
    * the module imports WITHOUT raising. This is the RED leg against the
      heredoc form: the old body, imported, dies ``SystemExit(3)`` (verified —
      see the docstring of ``test_module_imports_without_raising``);
    * ``main`` is a callable that takes an argv list, so a caller can drive it
      in-process rather than through a fork;
    * the module carries a ``__main__`` guard, so ``python3 <file>`` still
      behaves exactly as the heredoc did;
    * ``run_engine`` in the tool invokes the MODULE FILE, not a heredoc — a
      regression that pastes the engine back into stdin reddens here.

Every leg is milliseconds: this module never runs the 117-case selftest.
"""

from __future__ import annotations

import re
import subprocess
import sys

import pytest

import conftest as cf

TOOL = cf.tool_path("oc-harvest-census")
ENGINE = cf.TOOLS_DIR / "lib" / "oc_harvest_census_engine.py"


def _import_probe(code: str, timeout: int = 60):
    """Run ``code`` in a CHILD interpreter with tools/lib importable.

    A child, not ``importlib`` in-process: the engine inserts ``tools/lib`` on
    ``sys.path`` itself and would otherwise pollute this interpreter for every
    later leg. ``OC_TOOLS_DIR`` is passed so the engine resolves its shared libs
    the same way the tool does.
    """
    return subprocess.run(
        [sys.executable, "-c", code],
        capture_output=True, text=True, timeout=timeout,
        env={"PATH": "/usr/bin:/bin", "OC_TOOLS_DIR": str(cf.TOOLS_DIR),
             "HOME": "/tmp", "PYTHONDONTWRITEBYTECODE": "1"},
        cwd=str(cf.TOOLS_DIR.parent),
    )


# =============================================================================
# RED against the heredoc, GREEN now
# =============================================================================
def test_module_exists_and_is_a_file():
    assert ENGINE.is_file(), (
        "%s is missing — the engine went back into a heredoc (a stdin script "
        "can never have a .pyc, and cannot be imported)" % ENGINE)


def test_module_imports_without_raising():
    """THE RED LEG. Against the heredoc body this raises ``SystemExit(3)``.

    Reproduced before the fix by feeding the extracted body to a child:

        $ python3 -c "import engine_body"
        oc-harvest-census: cannot import tools/lib/oc_claims.py (...)
        IMPORT RAISED SystemExit(3)

    and, with the import satisfiable, it still died at ``action = sys.argv[1]``
    (``IndexError``) or ``sys.exit(3)`` on the PR-list fetch. A module must be
    importable with NO argv and NO side effects; that is the whole prize.
    """
    res = _import_probe(
        "import sys; sys.path.insert(0, %r)\n"
        "import oc_harvest_census_engine as m\n"
        "print('OK', callable(m.main))\n" % str(ENGINE.parent))
    assert res.returncode == 0, (
        "importing %s failed (rc=%s) — the engine is not importable, so every "
        "caller must fork an interpreter again:\n%s"
        % (ENGINE.name, res.returncode, (res.stdout + res.stderr)[-800:]))
    assert "OK True" in res.stdout, (
        "the module imported but exposes no callable main():\n%s"
        % (res.stdout + res.stderr)[-600:])


def test_module_has_a_main_guard():
    """Without the guard, ``python3 <file>`` would import-and-do-nothing, and
    the module's own behaviour would depend on how it was reached."""
    text = ENGINE.read_text(encoding="utf-8", errors="replace")
    assert re.search(r'^if __name__ == ["\']__main__["\']:', text, re.M), (
        "%s has no `if __name__ == '__main__'` guard — the module cannot be both "
        "importable and executable" % ENGINE.name)


def test_main_accepts_an_argv_list():
    """In-process driving is the point: ``main(argv)`` must take the arguments
    as a parameter, not read ``sys.argv`` behind the caller's back."""
    text = ENGINE.read_text(encoding="utf-8", errors="replace")
    m = re.search(r"^def main\((.*?)\):", text, re.M)
    assert m, "%s has no `def main(...)`" % ENGINE.name
    assert "argv" in m.group(1), (
        "main() takes %r — it must accept an argv list so a caller can drive it "
        "in-process (that is what collapses N forks into one import)"
        % m.group(1))


# =============================================================================
# the tool must call the module, not re-embed the engine
# =============================================================================
def test_run_engine_invokes_the_module_file():
    """The tool's ``run_engine`` must name the module path.

    A heredoc here would silently restore the compile-per-call cost AND make
    the importable module dead code, which is the failure mode a refactor like
    this one invites.
    """
    text = TOOL.read_text(encoding="utf-8", errors="replace")
    body = text.split("run_engine() {", 1)
    assert len(body) == 2, "oc-harvest-census has no run_engine()"
    fn = body[1].split("\n}", 1)[0]
    assert "oc_harvest_census_engine.py" in fn, (
        "run_engine() does not invoke oc_harvest_census_engine.py:\n%s"
        % fn[:600])
    assert "python3 - " not in fn and "python3 -$" not in fn, (
        "run_engine() still pipes the engine through stdin:\n%s" % fn[:600])


def test_engine_heredoc_is_gone():
    """No 3,000-line ``<<'OCPY'`` engine block may survive in the tool.

    The tool legitimately keeps SMALL heredocs (a ~30-line record writer at
    :505); the engine was 3,329 lines. The bound is generous and one-sided: it
    can only red on a block that is the engine.
    """
    text = TOOL.read_text(encoding="utf-8", errors="replace")
    for m in re.finditer(r"<<'OCPY'\n(.*?)\nOCPY", text, re.S):
        n = m.group(1).count("\n") + 1
        assert n < 500, (
            "a %d-line heredoc engine is back in oc-harvest-census — extract it "
            "to tools/lib/ and import it (#294)" % n)
