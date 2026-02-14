#!/bin/bash
set -euo pipefail

EPISODE_FILE="$1"
TITLE="${2:-}"
DESCRIPTION="${3:-}"

AD_FILE="/podcast/assets/nonsense monthly ad.m4a"
THEME_FILE="/podcast/assets/2025-05-05 code with jason theme.wav"
OUTPUT_FILE="/podcast/output/episode.mp3"
TRANSCRIPT_FILE="/podcast/output/transcript.txt"

if [ ! -f "$EPISODE_FILE" ]; then
  echo "Error: Episode file not found: $EPISODE_FILE"
  exit 1
fi

# Get next episode number from Buzzsprout
EPISODE_NUMBER=""
if [ -n "${BUZZSPROUT_API_TOKEN:-}" ] && [ -n "${BUZZSPROUT_PODCAST_ID:-}" ]; then
  echo "Fetching episode list for numbering..."
  EPISODES_JSON=$(curl -s -H "Authorization: Token token=${BUZZSPROUT_API_TOKEN}" \
    "https://www.buzzsprout.com/api/${BUZZSPROUT_PODCAST_ID}/episodes.json")
  EPISODE_NUMBER=$(echo "$EPISODES_JSON" | python3 -c "
import json, sys, re
episodes = json.loads(sys.stdin.read())
max_num = 0
for ep in episodes:
    match = re.match(r'^(\d+)\s*-\s*', ep.get('title', ''))
    if match:
        max_num = max(max_num, int(match.group(1)))
print(max_num + 1)
")
  echo "Next episode number: $EPISODE_NUMBER"
fi

# Transcribe if no title provided
if [ -z "$TITLE" ] || [ -z "$DESCRIPTION" ]; then
  echo "Transcribing episode..."
  python3 /podcast/transcribe.py "$EPISODE_FILE" > "$TRANSCRIPT_FILE"
  echo "Transcript saved to: $TRANSCRIPT_FILE"

  echo "Generating title and description..."
  SUMMARY_JSON=$(python3 /podcast/summarize.py < "$TRANSCRIPT_FILE")
  echo "AI suggestion: $SUMMARY_JSON"

  if [ -z "$TITLE" ]; then
    RAW_TITLE=$(echo "$SUMMARY_JSON" | python3 -c "import json,sys; print(json.loads(sys.stdin.read())['title'])")
    if [ -n "$EPISODE_NUMBER" ]; then
      TITLE="${EPISODE_NUMBER} - ${RAW_TITLE}"
    else
      TITLE="$RAW_TITLE"
    fi
  fi
  if [ -z "$DESCRIPTION" ]; then
    DESCRIPTION=$(echo "$SUMMARY_JSON" | python3 -c "
import json, sys
data = json.loads(sys.stdin.read())
desc = data['description']
links = data.get('links', [])
if links:
    desc += '\n\nLinks:\n'
    for link in links:
        desc += f\"- {link['label']}: {link['url']}\n\"
print(desc)
")
  fi
fi

echo ""
echo "Title: $TITLE"
echo "Description: $DESCRIPTION"
echo ""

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
    [1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo,silenceremove=stop_periods=-1:stop_duration=0.5:stop_threshold=-40dB[a1]; \
    [2:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo,silenceremove=start_periods=1:start_duration=0:start_threshold=-40dB[a2]; \
    [3:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo,silenceremove=stop_periods=-1:stop_duration=0.5:stop_threshold=-40dB[a3]; \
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
