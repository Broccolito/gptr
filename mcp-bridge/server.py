# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Start gptr's MCP bridge from the plugin folder: `uv run --locked --script server.py`."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "src"))

from gptr_mcp_bridge.server import main  # noqa: E402

raise SystemExit(main())
