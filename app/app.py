import json
import os
import sys
from pathlib import Path

CONFIG_PATH = Path(os.getenv("APP_CONFIG_PATH", "/app/config/settings.json"))
DATA_DIR = Path(os.getenv("APP_DATA_DIR", "/app/data"))


def main() -> int:
    print("Starting lab-python service...", flush=True)

    # Fail immediately after startup if the expected config file is missing
    if not CONFIG_PATH.exists():
        print(f"ERROR: Required config not found at {CONFIG_PATH}", file=sys.stderr, flush=True)
        return 1

    with CONFIG_PATH.open("r", encoding="utf-8") as f:
        config = json.load(f)

    # Fail immediately if /app/data does not exist (since RUN mkdir -p /app/data was omitted)
    if not DATA_DIR.is_dir():
        print(f"ERROR: Required data directory missing: {DATA_DIR}", file=sys.stderr, flush=True)
        return 1

    state_file = DATA_DIR / "startup.state"
    state_file.write_text(json.dumps({"status": "ready", "config": config}), encoding="utf-8")
    print(f"Service initialized cleanly using {CONFIG_PATH}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
