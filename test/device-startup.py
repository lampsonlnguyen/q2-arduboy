#!/usr/bin/env python3
"""Launch the shipped MIPS app normally using a test framebuffer, not --smoke."""
import os
import pathlib
import shutil
import socket
import subprocess
import sys
import tempfile
import time

sysroot, binary, shim, rom = (str(pathlib.Path(x).resolve()) for x in sys.argv[1:5])
sock_path = "/tmp/q2-arduboy.input.sock"

def wait_for(test, proc, log, timeout=30):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if test():
            return
        if proc.poll() is not None:
            raise RuntimeError(f"app exited {proc.returncode}: {log()}")
        time.sleep(0.05)
    raise RuntimeError(f"startup/game timeout: {log()}")

with tempfile.TemporaryDirectory(prefix="q2-arduboy-startup-") as tmp:
    root = pathlib.Path(tmp)
    data, roms = root / "data", root / "roms"
    data.mkdir()
    roms.mkdir()
    log_path = data / "q2-arduboy.log"
    ready, fb = root / "ready", root / "fb.raw"
    def log():
        return log_path.read_text(errors="replace") if log_path.exists() else ""
    for game in (False, True):
        if game:
            shutil.copyfile(rom, roms / "ardugolf.hex")
        ready.unlink(missing_ok=True)
        log_path.unlink(missing_ok=True)
        env = dict(os.environ, Q2_ARDUBOY_DATA=str(data), Q2_ARDUBOY_ROMS=str(roms),
                   Q2_ARDUBOY_EMUHUB="1", Q2_ARDUBOY_READY=str(ready), Q2_TEST_FB=str(fb))
        with subprocess.Popen(["qemu-mipsel", "-L", sysroot, "-E", "LD_PRELOAD="+shim, binary],
                              env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as proc:
            try:
                wait_for(lambda: ready.exists() and "first frame presented" in log(), proc, log)
                assert fb.stat().st_size == 320 * 375 * 4 * 2
                assert any(fb.read_bytes()), "framebuffer is blank"
                assert "GPIO=forwarded" in log(), log()
                assert "ALSA: opening" not in log(), log()
                if game:
                    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
                        s.sendto(b"k d 218", sock_path)
                        s.sendto(b"k u 218", sock_path)
                    wait_for(lambda: "First cartridge video frame received" in log(), proc, log)
                proc.terminate()
                proc.wait(timeout=10)
                assert proc.returncode == 0, f"exit {proc.returncode}: {log()}"
                print("PASS:", "ROM browser and forwarded Centre start actual game" if game else "empty library startup and first frame")
                print(log())
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
                out, err = proc.communicate()
                if err:
                    print(err.decode(errors="replace"), file=sys.stderr)
                if out:
                    print(out.decode(errors="replace"))
