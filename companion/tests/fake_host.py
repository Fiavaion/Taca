"""A stand-in for the PowerShell speech host: same line protocol, no voice."""
import base64
import os
import sys
import time

log_path = sys.argv[1]
print("ready", flush=True)
for line in sys.stdin:
    rate, volume, payload = line.rstrip("\n").split(" ")
    text = base64.b64decode(payload).decode("utf-8")
    with open(log_path, "a", encoding="utf-8") as handle:
        handle.write(f"{os.getpid()}|{rate}|{volume}|{text}\n")
    if text == "die":
        os._exit(3)
    if text == "hang":
        time.sleep(60)
    print("done", flush=True)
