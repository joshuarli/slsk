---
name: seek
description: >-
  Find the best-quality available copy of a track on Soulseek, download it,
  finish its metadata and artwork with the bundled music tool, keep an ALAC
  master, and encode tiered AAC for Apple Music on iOS. Weigh genuine quality
  above availability. Use when the user asks to find, search for, tag,
  download, or encode music with slsk, especially when quality matters
  (lossless, CD rip, hi-res) or a first result looks too low quality.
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

## 2. Keep masters and encodes separate

`slsk download` writes to the configured download directory. Move finished
downloads into `~/Sync/M/Soulseek/Incoming`, then run the pipeline in section 8:

```sh
IN_DIR="$HOME/Sync/M/Soulseek/Incoming"
MASTER_DIR="$HOME/Sync/M/Soulseek/Source"
AAC_DIR="$HOME/Sync/M/Soulseek/Encodes"
mkdir -p "$IN_DIR" "$MASTER_DIR" "$AAC_DIR"
```

`$MASTER_DIR` holds one master per track: ALAC when the lossless round-trip
verifies, otherwise the original lossless file; lossy-only downloads stay in
their original format. `$AAC_DIR` holds the Apple-ready AAC encodes. Original
FLACs are not kept once ALAC verifies, so there is one source of truth.

## 3. Search several queries, not just the exact phrase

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

## 4. Match the requested recording, not just the query

A search returns whole album folders, so filter by the file's path:

- The filename must name the requested track. A sibling file from the same
  folder (for example `02 FACT 2.flac`) is not the track.
- Exclude alternate versions (`alternative guitar version`, `live`, `remix`)
  unless the user asked for them. They are different recordings, so their
  bit depth and sample rate are not comparable to the main track.
- Prefer the intended release/artist when the path names it.

## 5. Rank genuine quality above the metadata numbers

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

## 6. Availability breaks ties and supplies fallbacks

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

## 7. Finish metadata and artwork

The music tool is bundled in this repository, so no external checkout is
needed. It needs `fpcalc`, `ACOUSTID_API_KEY` (read from `vault` when unset),
and network access to AcoustID/MusicBrainz; cover art comes from Cover Art
Archive by the release MBID already in the file.

```sh
MUSIC_DIR="$HOME/repos/slsk/tools/music"
uv run --project "$MUSIC_DIR" music tag -y FILE       # fingerprint and write MBIDs
uv run --project "$MUSIC_DIR" music art --embed FILE  # front cover for the stored release
uv run --project "$MUSIC_DIR" music audit FILE --json # expect "complete"
```

Tag the ALAC masters in `$MASTER_DIR`, not the raw downloads: ffmpeg does not
carry MusicBrainz freeform tags from FLAC into ALAC. After tagging, copy the
masters back to `$IN_DIR` and re-run section 8 with `--overwrite` so the AAC
files inherit those tags.

`tag` lists every release candidate when the fingerprint matches several, so
in non-interactive runs pipe in the selection that matches the source edition
(date, country, catalog number or `[CD-FLAC]` path), rather than taking the
first row. It renames the file to the selected title, so re-run `slsk shares
reindex` afterwards if the directory is shared. A MusicBrainz 503 still leaves
enough identity for `art` to work; a genuine identity failure is reported.
`music scan` needs a working `ffmpeg` with the `null` muxer for its spectral
verdict; an `Error` verdict there can mean the local ffmpeg shim failed, not
that the file is bad. Its codec, tag and cover readings remain reliable.

## 8. Master to ALAC, then encode AAC

The bundled `music transcode` only remuxes or encodes AAC — it does not make
ALAC masters or tiered AAC. Use the helper shipped with this skill after
tagging and artwork (section 7) are done in `$IN_DIR`:

```sh
PIPELINE="$HOME/repos/slsk/.agents/skills/seek/scripts/prepare_apple.sh"
sh "$PIPELINE"                 # Incoming -> Source + Encodes
sh "$PIPELINE" --overwrite     # re-encode existing outputs
```

For each download:

1. A lossless FLAC/WAV/AIFF becomes an ALAC master in `$MASTER_DIR` only when
   the round-trip verifies — same sample rate, bit depth and duration. ALAC is
   kept because it is lossless and plays natively in Apple Music on iOS; the
   original FLAC is deleted. If verification fails, the original is kept as
   the master instead. Sources above 24 bit or in floating point are never
   silently downconverted.
2. A lossy download (MP3/Opus) stays in its original format as the master;
   ALAC would only inflate it. Report that no lossless copy was found.
3. The master is encoded to AAC in `$AAC_DIR` with Apple's `aac_at` encoder:
   320 kbps CBR for 24-bit or >=48 kHz masters, 256 kbps ABR for 16-bit/44.1
   kHz CD rips. Above 48 kHz is downsampled to 48 kHz; 44.1 kHz is left alone.

Metadata and embedded cover art are copied from the download through both
stages, and each output is verified before it is published. MusicBrainz and
AcoustID freeform tags are copied from the master to the AAC with the bundled
mutagen tool, since ffmpeg drops them. This needs a full
ffmpeg with the native `alac` encoder; the minimal ffmpeg on `PATH` does not
have one, so set `FFMPEG` to a capable binary when running the helper. The AAC
encoder is capability-checked: Apple's `aac_at` is used when present, with a
native AAC fallback elsewhere. Check final tags with
`uv run --project "$MUSIC_DIR" music tag --read` or `ffprobe`.

## 9. Verify and report

Check the download's byte count against the result's `size`, then confirm
`slsk transfer list --json` reports `completed`. Keep one master per track in
`$MASTER_DIR`; remove lower-quality copies downloaded for comparison. Confirm
each file in `$AAC_DIR` is `aac` at the tiered bitrate with the expected tags
and cover art. Report the artist, track, release, source format, sample rate,
bit depth, source peer, master path, encode path, and the reason this copy beat
the alternatives — including "no lossless copy found" when true.

## 10. Name files from metadata

Finish with the bundled naming script, which applies
`<artist> - <album> - <track> - <title>.<ext>` in both directories:

```sh
uv run --project "$MUSIC_DIR" python \
  "$HOME/repos/slsk/.agents/skills/seek/scripts/name_from_metadata.py"
```

Track numbers are zero-padded and multi-disc releases use `disc-track`. The
album tag carries the LP/EP/single/compilation identity, so no synthetic
release-type token is added. Run this after the last pipeline pass: a later
pass would write title-named files again.
