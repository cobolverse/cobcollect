# SPDX-License-Identifier: MIT
"""TC-RECV-015 TC-RECV-016. Interrupt each queue sync and restart twice."""
from pathlib import Path
import subprocess
import tempfile

from receiver import ROOT, files, settings

PROBE = ROOT / "build/queue-probe"


def probe(directory, point="inspect", expect=0):
    env = settings(str(directory), MODE="forward",
                   ENDPOINT="http://127.0.0.1:4320/v1/traces")
    child = subprocess.run([PROBE, str(point)], env=env, capture_output=True,
                           timeout=4, text=True)
    assert child.returncode == expect, (directory, point, child.returncode, expect)
    return int(child.stdout) if child.stdout else None


def evidence(d):
    assert probe(d) == 0
    pending = d / ".cc/pending"
    pending.write_bytes(b"unidentified private record")
    pending.chmod(0o600)
    original = (d / ".cc/journal").read_bytes()
    probe(d, expect=1)
    assert pending.read_bytes() == b"unidentified private record"
    assert original == (d / ".cc/journal").read_bytes()
    pending.unlink()
    # A valid but uncommitted snapshot must survive if a later check fails.
    probe(d, 1, 79)
    snapshot = pending.read_bytes()
    unmanaged = d / ".cc/notes"
    unmanaged.touch(mode=0o600)
    probe(d, expect=1)
    assert pending.read_bytes() == snapshot
    unmanaged.unlink()
    assert probe(d) == 0 and not pending.exists()
    # Verify the reservation digest, not just the length or private mode.
    probe(d, 3, 79)
    temporary = pending.read_bytes()
    pending.write_bytes(b"x" * len(temporary))
    probe(d, expect=1)
    assert pending.read_bytes() == b"x" * len(temporary)
    pending.write_bytes(temporary)
    assert probe(d) == 0 and not pending.exists()
    # A successful send was journalled. An unrelated entry makes startup
    # ambiguous. Defer *all* cleanup until the complete directory validates.
    probe(d, 11, 79)
    completed, = files(d)
    assert completed.name == f"{2:020d}.json", "an interrupted reservation was reused"
    unexpected = d / "unmanaged"
    unexpected.touch(mode=0o600)
    probe(d, expect=1)
    assert completed.is_file(), "recovery deleted a batch before validating the directory"
    unexpected.unlink()
    assert probe(d) == 0 and not completed.exists()


def matrix(d):
    # Two journal syncs per snapshot. The payload is renamed before sync
    # four. Completion is renamed before sync eleven. No network is involved.
    barriers = probe(d, 0)
    assert barriers == 14
    for point in range(1, barriers + 1):
        for failure in (point, -point):
            exit_code = 79 if failure > 0 else 3 if point <= 7 else 4 if point <= 9 else 5
            probe(d, failure, exit_code)
            expected = int(4 <= point <= 10)
            assert probe(d) == probe(d) == expected, failure
            assert len(files(d)) == expected
            if expected:
                # Continue the next case in a fresh directory, preserving
                # outstanding forward batches from the previous case.
                d = d.parent / f"case-{failure}"
                d.mkdir(mode=0o700)
    print(f"{2 * barriers} crash and ENOSPC barriers, repeated recovery: ok")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        queue = Path(tmp) / "queue"
        queue.mkdir(mode=0o700)
        evidence(queue)
        matrix(queue)
