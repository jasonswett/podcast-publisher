#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$SCRIPT_DIR"
ASSETS_DIR="/Users/jasonswett/Documents/Code with Jason Podcast"

if [ $# -lt 1 ]; then
  echo "Usage: $0 <episode-wav-file> [title] [description] [artwork-file]"
  echo ""
  echo "If title/description are omitted, AI will generate them from the transcript."
  echo ""
  echo "Example:"
  echo "  $0 /path/to/episode.wav"
  echo "  $0 /path/to/episode.wav \"Interview with Jane Doe\" \"We talk about Rails\" /path/to/photo.jpg"
  exit 1
fi

EPISODE_FILE="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
TITLE="${2:-}"
DESCRIPTION="${3:-}"
ARTWORK="${4:-}"

# Load env (global first, then project-level overrides)
if [ -f "$HOME/.claude/.env" ]; then
  set -a
  source "$HOME/.claude/.env"
  set +a
fi
if [ -f "$PROJECT_DIR/.env" ]; then
  set -a
  source "$PROJECT_DIR/.env"
  set +a
fi

# Build the Docker image
echo "Building Docker image..."
docker build -t podcast-publisher "$SCRIPT_DIR"

DOCKER_ARGS=(
  --rm
  -v "$ASSETS_DIR:/podcast/assets:ro"
  -v "$EPISODE_FILE:/podcast/input/episode.wav:ro"
  -v "$SCRIPT_DIR/output:/podcast/output"
  -e "BUZZSPROUT_API_TOKEN=${BUZZSPROUT_API_TOKEN:-}"
  -e "BUZZSPROUT_PODCAST_ID=${BUZZSPROUT_PODCAST_ID:-}"
  -e "OPENAI_API_KEY=${OPENAI_API_KEY:-}"
  -e "ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY:-}"
)

if [ -n "$ARTWORK" ]; then
  ARTWORK_FILE="$(cd "$(dirname "$ARTWORK")" && pwd)/$(basename "$ARTWORK")"
  DOCKER_ARGS+=(-v "$ARTWORK_FILE:/podcast/input/artwork:ro")
  DOCKER_ARGS+=(-e "ARTWORK_FILE=/podcast/input/artwork")
fi

CMD_ARGS=(/podcast/input/episode.wav)
if [ -n "$TITLE" ]; then
  CMD_ARGS+=("$TITLE")
fi
if [ -n "$DESCRIPTION" ]; then
  CMD_ARGS+=("$DESCRIPTION")
fi

docker run "${DOCKER_ARGS[@]}" podcast-publisher "${CMD_ARGS[@]}"
