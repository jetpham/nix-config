import json
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile

import lz4.block


MAGIC = b"mozLz40\0"


def configure_routing(path: Path) -> None:
    try:
        original = path.read_bytes()
    except FileNotFoundError:
        original = None

    if original is None:
        routing = {"routes": []}
    else:
        if not original.startswith(MAGIC):
            raise ValueError("unrecognized Zen routing file format")
        routing = json.loads(lz4.block.decompress(original[len(MAGIC):]))
        if not isinstance(routing, dict):
            raise ValueError("expected a JSON object in the Zen routing file")

    if routing.get("defaultRouteExternal") == "most-recent-space":
        return

    routing["defaultRouteExternal"] = "most-recent-space"
    payload = MAGIC + lz4.block.compress(json.dumps(routing).encode("utf-8"))
    with NamedTemporaryFile(dir=path.parent, prefix=".zen-routing-", delete=False) as file:
        temporary = Path(file.name)
    try:
        temporary.write_bytes(payload)
        try:
            previous = path.read_bytes()
        except FileNotFoundError:
            previous = None
        if previous != original:
            raise ValueError("Zen changed its routing file during activation")
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        configure_routing(Path(sys.argv[1]))
    except (OSError, ValueError, lz4.block.LZ4BlockError) as error:
        print(f"Could not update the Zen external-link destination: {error}", file=sys.stderr)
