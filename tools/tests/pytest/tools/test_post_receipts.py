"""`oc-post-receipts` (§14).

A small section that the RC table does NOT cover, folded here so the README's
"Not ported" row is not a false inventory.

The tool maps a forum TOPIC to a ``(chat_id, message_thread_id)`` pair, and the
defect it pins is that it used to pass the bare topic as ``chat_id`` — which
Telegram answers with a 400. Both directions are asserted, because "the right
mapping appears" alone would pass a tool that emits BOTH the correct pair and
the broken one.

§27 (`oc-upstream-delta`'s bad-`--repo` leg) is GONE with #353: the tool is
archived at ``tools/archive/oc-upstream-delta`` and its only live caller,
``oc-status watch --with-delta``, is retired and now refuses the flag. The leg
tested a tool nothing can reach; the refusal itself is asserted where it
belongs, in ``tools/tests/deploy-selftest.sh`` §16b.
"""

from __future__ import annotations

import pytest

import conftest as cf

POST_RECEIPTS = cf.TOOLS_DIR / "archive" / "oc-post-receipts"

FORUM_CHAT = "-100777000111"
TOPIC = "30129"


# =============================================================================
# §14 — oc-post-receipts
# =============================================================================
def test_topic_maps_to_chat_and_thread(run_tool):
    """The correct pair is emitted: ``chat_id=<forum> -d message_thread_id=<topic>``."""
    res = run_tool([str(POST_RECEIPTS), "--dry-run", "--topic", TOPIC,
                    "--text", "mapping"], timeout=120,
                   env={"OC_FORUM_CHAT_ID": FORUM_CHAT})
    assert res.rc == 0, "dry-run rc=%s\n%s" % (res.rc, res.combined[-600:])
    want = "chat_id=%s -d message_thread_id=%s" % (FORUM_CHAT, TOPIC)
    assert want in res.combined, (
        "topic->chat/thread mapping missing (want %r in the dry-run output):\n%s"
        % (want, res.combined[-900:]))


def test_topic_is_never_passed_as_chat_id(run_tool):
    """The regression half: the bare topic must not appear as ``chat_id``.

    Telegram answers a bare topic in ``chat_id`` with a 400, so this is the
    defect that made the mapping necessary. Asserted separately from the pair
    above because a tool that emits BOTH would pass that leg alone.
    """
    res = run_tool([str(POST_RECEIPTS), "--dry-run", "--topic", TOPIC,
                    "--text", "mapping"], timeout=120,
                   env={"OC_FORUM_CHAT_ID": FORUM_CHAT})
    assert "-d chat_id=%s" % TOPIC not in res.combined, (
        "the bare topic is STILL used as chat_id (Telegram 400 regression):\n%s"
        % res.combined[-900:])


def test_plain_dry_run_is_rc0(run_tool):
    res = run_tool([str(POST_RECEIPTS), "--dry-run", "--topic", TOPIC,
                    "--text", "suite-triggered"], timeout=120)
    assert res.rc == 0, "plain dry-run rc=%s\n%s" % (res.rc, res.combined[-600:])


def test_receipt_artifact_dry_run_is_rc0(run_tool):
    # 300s, not the file's usual 120s: this is the ONE case that takes the
    # ``--receipt-artifact`` path, which sha256sums /usr/local/bin/opencrabs
    # (108 MB) on every call. Warm that is 0.52-0.56s, but the same invocation
    # measured 0.81s / 2.89s / 7.67s / 14.13s / 50.26s across five runs under
    # varying box load -- a 62x spread from page-cache contention on the 108 MB
    # read. At 120s the bound sat inside that tail and reddened the gate on a
    # busy box (#299). The assertion is ``rc == 0``, which is load-independent;
    # only the deadline was wrong.
    res = run_tool([str(POST_RECEIPTS), "--receipt-artifact",
                    "--unit", "oc-restart-suite", "--dry-run"], timeout=300)
    assert res.rc == 0, "receipt-artifact dry-run rc=%s\n%s" % (
        res.rc, res.combined[-600:])


def test_bad_args_are_rc3(run_tool):
    """This tool's usage error is rc 3, not the fleet's 2 — its own contract."""
    res = run_tool([str(POST_RECEIPTS), "--bogus"], timeout=120)
    assert res.rc == 3, "oc-post-receipts --bogus rc=%s, want 3\n%s" % (
        res.rc, res.combined[-600:])
