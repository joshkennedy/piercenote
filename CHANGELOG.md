# Changelog

All notable changes to PierceNote will be documented in this file.

## [0.2.0] - 2026-03-30

### Added
- YouTube transcript import: paste a video or playlist URL, get transcripts without API keys
- Caption priority chain: manual captions, auto-generated captions, audio download fallback
- Playlist support: each video becomes its own Recording with metadata
- Speaker auto-matching from YouTube channel name against existing roster
- YouTube badge in sidebar and source URL in recording detail view
- CaptionParser for VTT/SRT to plaintext conversion with rolling-window dedup
- yt-dlp binary bundling with download script (`scripts/download-yt-dlp.sh`)

### Changed
- ProcessingCoordinator skips transcription when a transcript already exists (YouTube imports)
- Recording model gains optional sourceType and sourceURL fields (backward-compatible)

## [0.1.0] - 2026-03-23

### Added
- Native macOS app with SwiftUI and SwiftData
- Audio transcription via WhisperKit (multiple model sizes)
- LLM-powered content generation (MLX, Ollama, OpenAI, Anthropic backends)
- Watch folder for automatic audio file detection and processing
- Preset template packs: Church (6 templates), Podcast (5), Meeting (3)
- Full template editor with variable interpolation and live preview
- Drag-and-drop audio file import
- Multi-format export: Plain Text, Markdown, HTML, Rich Text
- Batch export all outputs for a recording
- Menu bar status indicator with processing state
- 6-step onboarding wizard
- macOS notifications for processing completion
- Keyboard shortcuts (Cmd+O open, Cmd+I inspector)
- Dark mode support
