"""Copy MusicBrainz/AcoustID freeform tags and cover art between MP4 files."""

import sys

from mutagen.mp4 import MP4, MP4Tags


def main() -> int:
    source, target = sys.argv[1:3]
    src = MP4(source).tags
    if src is None:
        return 0
    dst_file = MP4(target)
    dst = dst_file.tags
    if dst is None:
        dst = MP4Tags()
        dst_file.tags = dst
    for key, value in src.items():
        if str(key).startswith("----:com.apple.iTunes:") or str(key) == "covr":
            dst[key] = value
    dst.save(target)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
