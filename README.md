# PierceNote

Drop audio files, get content. A native macOS app that transcribes audio and generates structured text outputs using local or cloud AI.

## What it does

1. **Watch a folder** — PierceNote monitors a folder for new audio files (or drag-and-drop manually)
2. **Import from YouTube** — Paste a video or playlist URL to pull transcripts directly (no API keys needed)
3. **Transcribe** — WhisperKit transcribes audio locally on Apple Silicon (skipped when YouTube captions are available)
4. **Generate** — LLM processes the transcript through your templates to produce summaries, notes, descriptions, and more

## Use cases

**Churches** — Drop sermon audio or paste a YouTube link, get: paragraph summary, extended summary, YouTube description, podcast description, and small group discussion guide with questions woven into the content recap.

**Podcasts** — Drop episode audio or import from YouTube, get: show notes, episode summary, YouTube description, social media posts, and a blog post.

**Meetings** — Drop meeting recordings, get: action items, meeting summary, and key decisions.

All templates are fully customizable. Create your own or start from a preset.

## Requirements

- macOS 14.0 (Sonoma) or later
- Apple Silicon (M1 or later) — required for WhisperKit
- For cloud backends: OpenAI or Anthropic API key
- For local LLM: [Ollama](https://ollama.com) installed, or use the built-in MLX backend

## Building from source

```bash
# Install xcodegen if you don't have it
brew install xcodegen

# Generate the Xcode project
xcodegen generate

# Download yt-dlp for YouTube import support
./scripts/download-yt-dlp.sh

# Build
xcodebuild -scheme PierceNote -configuration Release build
```

Or open `PierceNote.xcodeproj` in Xcode and build with Cmd+B.

## Running tests

```bash
xcodebuild test -scheme PierceNote -configuration Debug
```

## Architecture

- **SwiftUI + SwiftData** — Native macOS app with persistent storage
- **WhisperKit** — On-device speech-to-text transcription
- **LLM backends** — MLX (local), Ollama (local), OpenAI (cloud), Anthropic (cloud)
- **FolderWatcher** — FSEvents-based directory monitoring
- **ProcessingCoordinator** — Orchestrates transcription → generation pipeline
- **YouTubeImporter** — Extracts captions and metadata via bundled yt-dlp (no API keys)
- **Template system** — Variable interpolation (`{{transcript}}`, `{{filename}}`, `{{date}}`) with preset packs

## Supported audio formats

MP3, WAV, M4A, FLAC, AAC, AIFF, OGG, WebM, WMA

## License

MIT — see [LICENSE](LICENSE)
