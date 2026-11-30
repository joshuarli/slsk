"""Name music files from their tags: <artist> - <album> - <track> - <title>."""

import argparse
import os
import re
import sys
from pathlib import Path

from slsk_music.tags import read_tags

AUDIO = {".flac", ".m4a", ".mp3", ".opus", ".ogg", ".wav", ".aiff", ".aif"}
DEFAULT_DIRS = ("~/Sync/M/Soulseek/Source", "~/Sync/M/Soulseek/Encodes")


def clean(value: str | None) -> str:
    value = re.sub(r"\s*[/\\:]\s*", " - ", value or "")
    return re.sub(r"\s+", " ", value).strip()


def name_for(path: Path) -> str:
    meta = read_tags(str(path))
    artist = clean(meta.artist or meta.albumartist) or "Unknown Artist"
    album = clean(meta.album) or "Unknown Album"
    title = clean(meta.title) or path.stem
    track = str(meta.tracknumber or "0").zfill(2)
    disc = meta.discnumber
    if disc and str(disc).isdigit() and int(disc) > 1:
        track = f"{int(disc)}-{track}"
    return f"{artist} - {album} - {track} - {title}{path.suffix}"


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__ + " Defaults: " + ", ".join(DEFAULT_DIRS) + ".",
        epilog="example: name_from_metadata.py ~/Sync/M/Soulseek/Encodes",
    )
    parser.add_argument("dirs", nargs="*", help="directories to rename in place (default: both library directories)")
    args = parser.parse_args()
    roots = [Path(d).expanduser() for d in args.dirs] or [Path(d).expanduser() for d in DEFAULT_DIRS]
    for root in roots:
        if not root.is_dir():
            print(f"error: not a directory: {root}", file=sys.stderr)
            return 2

    failed = 0
    try:
        for root in roots:
            for path in sorted(root.iterdir()):
                if path.is_symlink() or not path.is_file() or path.suffix.lower() not in AUDIO:
                    continue
                target = root / name_for(path)
                if target == path:
                    continue
                try:
                    os.link(path, target)
                except FileExistsError:
                    print(f"error: target exists: {target}", file=sys.stderr)
                    failed += 1
                    continue
                path.unlink()
                print(f"{path.name} -> {target.name}")
    except KeyboardInterrupt:
        print("\nInterrupted.", file=sys.stderr)
        return 130
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
