"""Print the UDID of an available iPhone simulator on the newest installed iOS runtime.

Used by CI so the workflow doesn't depend on which simulator names a given Xcode ships.
The device's name and runtime go to stderr for the log.
"""

import json
import re
import subprocess
import sys

# A general iOS runtime, e.g. "com.apple.CoreSimulator.SimRuntime.iOS-26-2". Device-specific
# runtimes carry a suffix ("...iOS-27-2-iPhone19-4") and are skipped.
RUNTIME = re.compile(r"\.iOS-(\d+)-(\d+)$")


def main() -> int:
    listing = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
    devices = json.loads(listing)["devices"]
    versions = {key: tuple(map(int, match.groups())) for key in devices if (match := RUNTIME.search(key))}
    runtimes = sorted(versions, key=versions.get, reverse=True)

    for runtime in runtimes:
        phones = [device for device in devices[runtime] if device["name"].startswith("iPhone")]
        if phones:
            phone = phones[0]
            print(f"Using {phone['name']} ({runtime})", file=sys.stderr)
            print(phone["udid"])
            return 0

    print("No available iPhone simulator found.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
