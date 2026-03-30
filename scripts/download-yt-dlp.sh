#!/bin/bash
# Download yt-dlp macOS binary for bundling with PierceNote.
# Run this before building if PierceNote/Resources/yt-dlp_macos doesn't exist.

set -e

DEST="$(dirname "$0")/../PierceNote/Resources/yt-dlp_macos"
URL="https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos"

if [ -f "$DEST" ]; then
    echo "yt-dlp_macos already exists at $DEST"
    echo "Delete it first if you want to re-download."
    exit 0
fi

mkdir -p "$(dirname "$DEST")"
echo "Downloading yt-dlp_macos..."
curl -L "$URL" -o "$DEST"
chmod +x "$DEST"
echo "Downloaded: $("$DEST" --version)"
