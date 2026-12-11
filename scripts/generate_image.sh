#!/usr/bin/env bash
# Generate an image with Nano Banana 3 through OpenRouter's Images API.
#
# The API key is read from OPENROUTER_API_KEY and is never written to this
# repository or printed. Usage:
#
#   OPENROUTER_API_KEY=... ./scripts/generate_image.sh PROMPT OUTPUT.png
#   ./scripts/generate_image.sh --aspect 4:3 --resolution 1K PROMPT OUTPUT.png
#
# Optional flags: --aspect RATIO (default 4:3), --resolution 1K|2K|4K|8K,
# --background auto|transparent|opaque (default opaque; transparent for the
# lock overlay).
set -euo pipefail

MODEL="${OPENROUTER_IMAGE_MODEL:-google/gemini-nano-banana-3}"
ASPECT="4:3"
RESOLUTION="2K"
BACKGROUND="opaque"

while [ "$#" -gt 0 ]; do
    case "$1" in
        --aspect)     ASPECT="${2:?missing aspect}"; shift 2 ;;
        --resolution) RESOLUTION="${2:?missing resolution}"; shift 2 ;;
        --background) BACKGROUND="${2:?missing background}"; shift 2 ;;
        -h|--help)
            sed -n '2,13p' "$0"
            exit 0
            ;;
        --) shift; break ;;
        -*) echo "unknown option: $1" >&2; exit 2 ;;
        *) break ;;
    esac
done

if [ "$#" -ne 2 ]; then
    echo "usage: $0 [--aspect 4:3] [--resolution 2K] PROMPT OUTPUT.png" >&2
    exit 2
fi

PROMPT="$1"
OUTPUT="$2"
: "${OPENROUTER_API_KEY:?OPENROUTER_API_KEY is not set}"

for command in curl jq base64; do
    command -v "$command" >/dev/null 2>&1 || {
        echo "missing required command: $command" >&2
        exit 1
    }
done

mkdir -p "$(dirname "$OUTPUT")"
tmp="$(mktemp "${OUTPUT}.XXXXXX")"
trap 'rm -f "$tmp"' EXIT

payload="$(jq -n \
    --arg model "$MODEL" \
    --arg prompt "$PROMPT" \
    --arg aspect "$ASPECT" \
    --arg resolution "$RESOLUTION" \
    --arg background "$BACKGROUND" \
    '{
        model: $model,
        prompt: $prompt,
        aspect_ratio: $aspect,
        resolution: $resolution,
        background: $background,
        n: 1,
        response_format: "b64_json"
    }')"

response="$(curl -sS --fail-with-body \
    -H "Authorization: Bearer $OPENROUTER_API_KEY" \
    -H "Content-Type: application/json" \
    -d "$payload" \
    "https://openrouter.ai/api/v1/images")"

b64="$(jq -r '.data[0].b64_json // empty' <<<"$response")"
if [ -z "$b64" ]; then
    url="$(jq -r '.data[0].url // empty' <<<"$response")"
    if [ -z "$url" ]; then
        echo "image API returned no image:" >&2
        jq -r '.error.message // .error // .' <<<"$response" >&2 || true
        exit 1
    fi
    curl -sS --fail --location "$url" -o "$tmp"
else
    base64 --decode <<<"$b64" >"$tmp"
fi

if command -v file >/dev/null 2>&1; then
    file -b "$tmp" | grep -qi 'image' || {
        echo "response was not an image" >&2
        exit 1
    }
fi

mv "$tmp" "$OUTPUT"
trap - EXIT
printf 'wrote %s (%s)\n' "$OUTPUT" "$(wc -c <"$OUTPUT") bytes"
