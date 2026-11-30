#!/bin/sh
# Soulseek download -> Apple Music master + tiered AAC encode.
#
# Masters go to MASTER_DIR: ALAC when the lossless round-trip verifies (native
# to Apple Music/iOS), otherwise the original lossless file. Lossy downloads
# stay lossy and are kept as-is. AAC_DIR gets AAC at 320 kbps CBR for 24-bit or
# >=48 kHz masters and 256 kbps ABR for 16-bit/44.1 kHz; >48 kHz goes to 48 kHz.
# Metadata and cover art are carried through both stages.
#
# usage: prepare_apple.sh [--overwrite] [INCOMING_DIR] [MASTER_DIR] [AAC_DIR]
# FFMPEG may name a full ffmpeg built with the native alac encoder.
set -eu

OVERWRITE=0
if [ "${1:-}" = "--overwrite" ]; then
  OVERWRITE=1
  shift
fi
IN_DIR="${1:-$HOME/Sync/M/Soulseek/Incoming}"
MASTER_DIR="${2:-$HOME/Sync/M/Soulseek/Source}"
AAC_DIR="${3:-$HOME/Sync/M/Soulseek/Encodes}"

staged_master=""
staged_aac=""
cleanup() {
  [ -z "$staged_master" ] || rm -f "$staged_master"
  [ -z "$staged_aac" ] || rm -f "$staged_aac"
}
trap cleanup 0
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$IN_DIR" "$MASTER_DIR" "$AAC_DIR"

encoders() {
  binary=$1
  listing=$("$binary" -hide_banner -encoders 2>/dev/null) || return 1
  printf '%s\n' "$listing" | awk '{ print $2 }'
}

CONFIGURED_FFMPEG=${FFMPEG:-}
FFMPEG=""
if [ -n "$CONFIGURED_FFMPEG" ]; then
  command -v "$CONFIGURED_FFMPEG" >/dev/null 2>&1 || {
    echo "error: FFMPEG is not executable: $CONFIGURED_FFMPEG" >&2
    exit 1
  }
  encoders "$CONFIGURED_FFMPEG" | awk '$0 == "alac" { found = 1 } END { exit found ? 0 : 1 }' || {
    echo "error: FFMPEG has no native alac encoder: $CONFIGURED_FFMPEG" >&2
    exit 1
  }
  FFMPEG=$CONFIGURED_FFMPEG
else
  candidate=$(command -v ffmpeg 2>/dev/null) || candidate=""
  if [ -n "$candidate" ]; then
    if encoders "$candidate" | awk '$0 == "alac" { found = 1 } END { exit found ? 0 : 1 }'; then
      FFMPEG=$candidate
    fi
  fi
fi
[ -n "$FFMPEG" ] || {
  echo "error: no ffmpeg with the native alac encoder; set FFMPEG to one" >&2
  exit 1
}
case $FFMPEG in
  */*) FFPROBE="$(dirname "$FFMPEG")/ffprobe" ;;
  *)   FFPROBE=ffprobe ;;
esac
[ -x "$FFPROBE" ] || command -v "$FFPROBE" >/dev/null 2>&1 || {
  echo "error: no ffprobe next to $FFMPEG" >&2
  exit 1
}

AAC_AT=0
encoders "$FFMPEG" | awk '$0 == "aac_at" { found = 1 } END { exit found ? 0 : 1 }' && AAC_AT=1

stream_field() {
  result=$("$FFPROBE" -v error -select_streams a:0 -show_entries "stream=$1" \
    -of default=nw=1:nk=1 "$2") || return 1
  printf '%s\n' "$result" | awk 'NR == 1 { print; exit }'
}

format_field() {
  result=$("$FFPROBE" -v error -show_entries "format=$1" \
    -of default=nw=1:nk=1 "$2") || return 1
  printf '%s\n' "$result" | awk 'NR == 1 { print; exit }'
}

bits_value() {
  case ${1:-} in
    ''|*[!0-9]*) printf '0\n' ;;
    *) printf '%s\n' "$1" ;;
  esac
}

verify_lossless() {
  src=$1
  dst=$2
  src_rate=$(stream_field sample_rate "$src") || return 1
  dst_rate=$(stream_field sample_rate "$dst") || return 1
  [ "$dst_rate" = "$src_rate" ] || return 1
  src_bits=$(bits_value "$(stream_field bits_per_raw_sample "$src")") || return 1
  dst_bits=$(bits_value "$(stream_field bits_per_raw_sample "$dst")") || return 1
  [ "$dst_bits" = "$src_bits" ] || return 1
  [ "$(stream_field codec_name "$dst")" = alac ] || return 1
  s=$(format_field duration "$src") || return 1
  d=$(format_field duration "$dst") || return 1
  [ -n "$s" ] && [ -n "$d" ] || return 1
  awk -v a="$s" -v b="$d" \
    'BEGIN { exit (a - b > 0.05 || b - a > 0.05) ? 1 : 0 }' || return 1
  return 0
}

masters=0
encodes=0
failed=0

for src in "$IN_DIR"/*; do
  [ -f "$src" ] || continue
  case ${src##*.} in
    flac|FLAC|wav|WAV|aiff|AIFF|aif|AIF|mp3|MP3|opus|OPUS|ogg|OGG|m4a|M4A) ;;
    *) continue ;;
  esac

  rate=$(stream_field sample_rate "$src") || {
    echo "error: cannot read sample rate: $src" >&2
    failed=$((failed + 1))
    continue
  }
  codec=$(stream_field codec_name "$src") || {
    echo "error: cannot read codec: $src" >&2
    failed=$((failed + 1))
    continue
  }

  stem=$(basename "$src")
  stem=${stem%.*}
  master="$MASTER_DIR/$stem.m4a"
  aac="$AAC_DIR/$stem.m4a"
  if [ -e "$aac" ] && [ "$OVERWRITE" -eq 0 ]; then
    echo "skip (exists): $aac"
    continue
  fi

  raw_bits=$(stream_field bits_per_raw_sample "$src") || {
    echo "error: cannot read bit depth: $src" >&2
    failed=$((failed + 1))
    continue
  }
  bits=$(bits_value "$raw_bits")
  fmt=$(stream_field sample_fmt "$src") || fmt=""
  make_alac=0
  case $codec in
    flac|pcm_s16le|pcm_s24le|pcm_s16be|pcm_s24be)
      case $fmt in
        flt|fltp|dbl|dblp) ;;
        *) [ "$bits" -le 24 ] && make_alac=1 ;;
      esac
      ;;
  esac

  if [ "$make_alac" -eq 1 ]; then
    staged_master=$(mktemp "$MASTER_DIR/.$stem.XXXXXX")
    if "$FFMPEG" -nostdin -hide_banner -loglevel error -y -i "$src" \
        -map 0:a:0 -map '0:v?' -c:a alac -c:v copy -f ipod \
        -disposition:v:0 attached_pic -map_metadata 0 -movflags +faststart \
        "$staged_master" && verify_lossless "$src" "$staged_master"; then
      mv -f "$staged_master" "$master"
      staged_master=""
      chmod 644 "$master"
      master_format=ALAC
      rm -f "$src"
    else
      rm -f "$staged_master"
      staged_master=""
      echo "warning: ALAC master rejected, keeping original: $src" >&2
      master="$MASTER_DIR/$stem.${src##*.}"
      master_format=${src##*.}
      mv -f "$src" "$master"
    fi
  else
    master="$MASTER_DIR/$stem.${src##*.}"
    master_format=${src##*.}
    mv -f "$src" "$master"
  fi
  masters=$((masters + 1))

  master_bits=$(stream_field bits_per_raw_sample "$master") || master_bits=""
  mbits=$(bits_value "$master_bits")
  if [ "$mbits" -ge 24 ] || [ "$rate" -ge 48000 ]; then
    bitrate=320k
    rate_mode=cbr
  else
    bitrate=256k
    rate_mode=abr
  fi
  if [ "$rate" -gt 48000 ]; then
    out_rate=48000
  else
    out_rate=$rate
  fi

  if [ "$AAC_AT" -eq 1 ]; then
    set -- -c:a aac_at -b:a "$bitrate" -aac_at_mode "$rate_mode"
  else
    set -- -c:a aac -b:a "$bitrate"
  fi

  staged_aac=$(mktemp "$AAC_DIR/.$stem.XXXXXX")
  if ! "$FFMPEG" -nostdin -hide_banner -loglevel error -y -i "$master" \
      -map 0:a:0 -map '0:v?' "$@" -ar "$out_rate" -c:v copy -f ipod \
      -disposition:v:0 attached_pic -map_metadata 0 -movflags +faststart \
      "$staged_aac"; then
    rm -f "$staged_aac"
    echo "error: AAC encode failed: $stem" >&2
    failed=$((failed + 1))
    continue
  fi

  aac_codec=$(stream_field codec_name "$staged_aac") || aac_codec=""
  aac_rate=$(stream_field sample_rate "$staged_aac") || aac_rate=""
  aac_dur=$(format_field duration "$staged_aac") || aac_dur=""
  master_dur=$(format_field duration "$master") || master_dur=""
  ok=1
  [ "$aac_codec" = aac ] || ok=0
  [ "$aac_rate" = "$out_rate" ] || ok=0
  if [ -n "$master_dur" ] && [ -n "$aac_dur" ]; then
    awk -v a="$master_dur" -v b="$aac_dur" \
      'BEGIN { exit (a - b > 0.1 || b - a > 0.1) ? 1 : 0 }' || ok=0
  fi
  if [ "$ok" -eq 0 ]; then
    rm -f "$staged_aac"
    echo "error: AAC verification failed: $stem" >&2
    failed=$((failed + 1))
    continue
  fi

  MUSIC_DIR="${MUSIC_DIR:-$HOME/repos/slsk/tools/music}"
  TAG_COPY="$HOME/repos/slsk/.agents/skills/seek/scripts/copy_mp4_tags.py"
  if [ "${master##*.}" = m4a ] && [ -d "$MUSIC_DIR" ] && [ -f "$TAG_COPY" ]; then
    if ! uv run --project "$MUSIC_DIR" python "$TAG_COPY" "$master" "$staged_aac"; then
      echo "error: could not copy master tags to AAC: $stem" >&2
      rm -f "$staged_aac"
      failed=$((failed + 1))
      continue
    fi
  fi

  mv -f "$staged_aac" "$aac"
  staged_aac=""
  chmod 644 "$aac"
  echo "ok: $stem [$master_format master, AAC $bitrate $rate_mode @ $out_rate Hz]"
  encodes=$((encodes + 1))
done

echo "masters=$masters encodes=$encodes failed=$failed"
[ "$failed" -eq 0 ]
