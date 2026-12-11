"""Shared test configuration: expose project modules on sys.path."""

import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]

# Generators import each other by module name (e.g. capacity_queue imports
# working_time), so their directory must be importable directly.
for _path in (
    PROJECT_ROOT / "src" / "generators",
    PROJECT_ROOT / "src" / "pipeline",
):
    sys.path.insert(0, str(_path))
