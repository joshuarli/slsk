#!/usr/bin/env python3
import json
import os
import sys


def failed(needs):
    return sorted(
        name
        for name, value in needs.items()
        if value.get("result") in ("failure", "cancelled")
    )


def main():
    bad = failed(json.loads(os.environ.get("NEEDS", "{}")))
    print("failed:", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
