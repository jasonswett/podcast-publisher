#!/bin/bash
set -euo pipefail

EPISODE_FILE="$1"
TITLE="$2"
DESCRIPTION="${3:-}"

AD_FILE="/podcast/assets/nonsense monthly ad.m4a"
THEME_FILE="/podcast/assets/2025-05-05 code with jason theme.wav"
OUTPUT_FILE="/podcast/output/episode.mp3"

if [ ! -f "$EPISODE_FILE" ]; then
  echo "Error: Episode file not found: $EPISODE_FILE"
  exit 1
fi

echo "Splicing audio..."
echo "  Ad: $AD_FILE"
echo "  Theme: $THEME_FILE"
echo "  Episode: $EPISODE_FILE"

# Convert all inputs to the same format (44100Hz, stereo, 16-bit PCM)
# then concatenate: ad -> theme -> episode -> theme
ffmpeg -y -loglevel warning \
  -i "$AD_FILE" \
  -i "$THEME_FILE" \
  -i "$EPISODE_FILE" \
  -i "$THEME_FILE" \
  -filter_complex "\
    [0:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a0]; \
    [1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a1]; \
    [2:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a2]; \
    [3:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a3]; \
    [a0][a1][a2][a3]concat=n=4:v=0:a=1[out]" \
  -map "[out]" -codec:a libmp3lame -b:a 192k "$OUTPUT_FILE"

echo "Audio spliced successfully: $OUTPUT_FILE"

# Upload to Buzzsprout if credentials are provided
if [ -n "${BUZZSPROUT_API_TOKEN:-}" ] && [ -n "${BUZZSPROUT_PODCAST_ID:-}" ]; then
  echo ""
  echo "Uploading to Buzzsprout..."

  CURL_ARGS=(
    -X POST
    -H "Authorization: Token token=${BUZZSPROUT_API_TOKEN}"
    -F "title=${TITLE}"
    -F "audio_file=@${OUTPUT_FILE}"
  )

  if [ -n "$DESCRIPTION" ]; then
    CURL_ARGS+=(-F "description=${DESCRIPTION}")
  fi

  if [ -n "${ARTWORK_FILE:-}" ] && [ -f "$ARTWORK_FILE" ]; then
    echo "  Artwork: $ARTWORK_FILE"
    CURL_ARGS+=(-F "artwork_file=@${ARTWORK_FILE}")
  fi

  RESPONSE=$(curl -s -w "\n%{http_code}" "${CURL_ARGS[@]}" \
    "https://www.buzzsprout.com/api/${BUZZSPROUT_PODCAST_ID}/episodes.json")

  HTTP_CODE=$(echo "$RESPONSE" | tail -1)
  BODY=$(echo "$RESPONSE" | head -n -1)

  if [ "$HTTP_CODE" = "201" ]; then
    echo "Episode uploaded successfully!"
    echo "$BODY"
  else
    echo "Error uploading episode (HTTP $HTTP_CODE):"
    echo "$BODY"
    exit 1
  fi
else
  echo ""
  echo "No Buzzsprout credentials provided. Spliced file is at: $OUTPUT_FILE"
  echo "To upload, set BUZZSPROUT_API_TOKEN and BUZZSPROUT_PODCAST_ID."
fi
