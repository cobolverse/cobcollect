# SPDX-License-Identifier: MIT
"""TC-RECV-015 TC-RECV-016. Storage errors, changed policy, corruption after a hard stop."""
from receiver import *

with tempfile.TemporaryDirectory() as root:
    d=Path(root)/"queue"
    d.mkdir(mode=0o700)
    env=settings(str(d))
    proc=subprocess.Popen([EXE],env=env,stderr=subprocess.PIPE)
    try:
        for i in range(100):
            try:
                request(path='/healthz')
                break
            except ConnectionError: time.sleep(.02)
        assert subprocess.run([EXE],env=env,capture_output=True,timeout=3).returncode==2
        for private in (d, d / ".cc"):
            private.chmod(0o750)
            request(path="/readyz", status=503)
            request(payload(S), 503)
            assert not files(d)
            private.chmod(0o700)
            request(path="/readyz")
        request(payload(S))
        # Exclusive-create collision injects an I/O failure before the next commit.
        temp=d/'.cc/pending'
        temp.symlink_to('/dev/null')
        request(payload(S),503)
        request(path='/readyz',status=503)
        assert len(files(d))==1
        proc.kill()
        proc.wait(4)
        assert subprocess.run([EXE],env=env,capture_output=True,timeout=3).returncode==1
        temp.unlink()
        changed=dict(env)
        del changed['COBCOLLECT_ALLOW_FILE']
        assert subprocess.run([EXE],env=changed,capture_output=True,timeout=3).returncode==1
        with serve(str(d)):
            assert request(path='/metrics')['occupied']==1
        batch,=files(d)
        batch.write_bytes(b"x"*batch.stat().st_size)
        assert subprocess.run([EXE],env=env,capture_output=True,timeout=3).returncode==1
        assert batch.exists()
    finally:
        if proc.poll() is None: proc.kill(); proc.wait()
    print("commit fault, exclusivity, crash, policy mismatch, tamper: ok")
