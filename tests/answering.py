import os
from pathlib import Path
import pty
import select
import subprocess
import sys
import time


def run(answers, command):
    master, slave = pty.openpty()
    process = subprocess.Popen(command, stdin=slave, stdout=slave, stderr=slave, start_new_session=True)
    os.close(slave)
    # The terminal holds the typed lines until gw reads each answer
    os.write(master, answers.encode())
    output = bytearray()
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        if select.select([master], [], [], 0.05)[0]:
            try:
                data = os.read(master, 65536)
            except OSError:
                break
            if not data:
                break
            output += data
        elif process.poll() is not None:
            break
    process.wait()
    os.close(master)
    (Path(os.environ["GW_TEST_DIR"]) / "terminal").write_bytes(bytes(output))
    return process.returncode


if __name__ == "__main__":
    sys.exit(run(sys.argv[1], sys.argv[2:]))
