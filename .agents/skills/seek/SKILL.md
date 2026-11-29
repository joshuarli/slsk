---
name: seek
description: >-
  Find the best-quality available copy of a track on Soulseek, download it, and
  finish its metadata and artwork with toolbox when available. Weigh genuine
  quality above availability. Use when the user asks to find, search for, tag,
  or download music with slsk, especially when quality matters (lossless, CD
  rip, hi-res) or a first result looks too low quality.
---

# seek

Find a good copy, not just the first copy. Quality outranks convenience;
availability breaks ties and provides fallbacks. All commands use the `slsk`
CLI (in this checkout: `./target/debug/slsk`). Always pass `--json`, branch on
the exit code, and read stdout as one JSON object per line.

## 1. Use one daemon, and wait for it

```sh
slsk daemon status --json >/dev/null 2>&1 || {
  slsk daemon >/dev/null 2>&1 &
  for _ in $(seq 30); do
    slsk daemon status --json >/dev/null 2>&1 && break
    sleep 1
  done
}
```

Never start a second login to work around a busy account; a daemon keeps one
session for every command and lets downloads outlive the command that queued
them.

## 2. Search several queries, not just the exact phrase

A long exact phrase often returns only lossy transcodes. Run the exact phrase
first, then shorter distinctive title and artist/album forms. Require lossless
and a free slot, and let the client rank quality first:

```sh
for q in "$PHRASE" "$TRACK_TITLE" "$ARTIST $ALBUM"; do
  slsk search "$q" --json --lossless --sort quality --free-slots > results.ndjson
done
```

Exit 4 means that query found nothing, not that the track is unavailable.
If every lossless query is empty, drop `--lossless` and compare the best lossy
copies; say plainly that no lossless copy was found.

## 3. Match the requested recording, not just the query

A search returns whole album folders, so filter by the file's path:

- The filename must name the requested track. A sibling file from the same
  folder (for example `02 FACT 2.flac`) is not the track.
- Exclude alternate versions (`alternative guitar version`, `live`, `remix`)
  unless the user asked for them. They are different recordings, so their
  bit depth and sample rate are not comparable to the main track.
- Prefer the intended release/artist when the path names it.

## 4. Rank genuine quality above the metadata numbers

`sample_rate` and `bit_depth` are hints from the peer's share index, not proof
of a better master. Apply this order:

1. Lossless (FLAC/WAV) over any bitrate of MP3/AAC. A 320 kbps MP3 is never
   the answer when a verified lossless copy exists.
2. A clearly labeled CD rip of the correct release over an unlabeled copy.
3. Within equal formats, higher bit depth and sample rate — but only after
   checking that they are real. A lone 24-bit/96 kHz copy of a CD-era release,
   or a file in a generic "HI RES" folder, is likely upsampled. Tags naming a
   streaming-service download bot also mark a transcode, not a better master.
4. Match the container to the source: 16-bit/44.1 kHz FLAC is the native
   format of a CD, so it beats a 48 kHz copy of the same CD even though 48 kHz
   is the larger number.

Download a candidate and inspect it when the metadata is ambiguous:

```sh
ffprobe -v error -show_entries stream=codec_name,sample_rate,bits_per_raw_sample \
  -show_entries format=size,bit_rate,format_name -of default=noprint_wrappers=1 FILE
ffprobe -v error -show_entries format_tags -of json FILE
```

## 5. Availability breaks ties and supplies fallbacks

Group peers by the same `(format, sample_rate, bit_depth, size)` and prefer a
group shared by several peers: identical sizes across peers indicate the same
rip and give somewhere to retry. Among peers in the chosen group prefer a free
slot and a high reported `speed`, but do not switch to a lower-quality group
for a faster peer. Keep the next two peers in the group ready.

```sh
jaq -c 'select(.user == "CHOSEN_PEER")' results.ndjson | slsk download --stdin --json
```

Exit 6 (transfer started but did not finish) often means that peer went
offline. Retry the next peer in the same group before reconsidering quality.

## 6. Finish metadata and artwork with toolbox, if present

If `~/repos/toolbox` exists, run its music commands from that directory with
`uv run tool music`. They need `fpcalc`, `ACOUSTID_API_KEY` (read from `vault`
when unset), and network access to AcoustID/MusicBrainz; cover art comes from
Cover Art Archive by the release MBID already in the file.

```sh
cd ~/repos/toolbox
uv run tool music tag -y FILE       # fingerprint, enrich, and write MBIDs
uv run tool music art --embed FILE  # front cover for the stored release
uv run tool music audit FILE --json # expect "complete"
```

`tag` lists every release candidate when the fingerprint matches several, so
in non-interactive runs pipe in the selection that matches the source edition
(date, country, catalog number or `[CD-FLAC]` path), rather than taking the
first row. It renames the file to the selected title, so re-run `slsk shares
reindex` afterwards if the directory is shared. A MusicBrainz 503 still leaves
enough identity for `art` to work; a genuine identity failure is reported.
`music scan` needs a working `ffmpeg` with the `null` muxer for its spectral
verdict; an `Error` verdict there can mean the local ffmpeg shim failed, not
that the file is bad. Its codec, tag and cover readings remain reliable.

## 7. Verify and report

Check the file's byte count against the result's `size`, then confirm
`slsk transfer list --json` reports `completed`. Remove lower-quality copies
downloaded during comparison so the download directory holds one answer.
Report the artist, track, release, format, sample rate, bit depth, source peer,
and the reason this copy beat the alternatives.
