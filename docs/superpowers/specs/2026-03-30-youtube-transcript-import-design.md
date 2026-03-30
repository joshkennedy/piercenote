# YouTube Transcript Import — Design Spec

## Overview

Add the ability to import transcripts directly from YouTube videos and playlists into PierceNote. Users paste a YouTube URL into a text field, and the app extracts captions/transcripts and metadata, creating Recordings that flow through the existing LLM generation pipeline. No YouTube authentication or API keys required.

## Caption Priority Chain

For each video, attempt extraction in this order:

1. **Manual captions** — human-uploaded subtitles (prefer English)
2. **Auto-generated captions** — YouTube's automatic speech recognition
3. **Audio download** — download audio and run through WhisperKit as last resort

## YouTubeImporter Service

New service at `PierceNote/Services/YouTubeImporter.swift`.

### Responsibilities

- Parse input URL to detect single video vs. playlist
- For playlists: enumerate all video URLs, then process each individually
- For each video, fetch captions or audio per the priority chain above
- Extract metadata: title, channel name, upload date, video URL
- Parse VTT/SRT caption output into clean plaintext (strip timestamps and formatting)
- Return structured results per video

### Result Type

```swift
struct YouTubeImportResult {
    let title: String
    let channelName: String
    let uploadDate: Date?
    let videoURL: String
    let transcript: String?   // nil if only audio was available
    let audioURL: URL?        // non-nil only for audio fallback
}
```

### yt-dlp Integration

- **Bundled binary:** Ship standalone `yt-dlp_macos` binary (~22MB) in app bundle `Resources/`
- **Execution:** Use `Process` (Foundation) to shell out, capture stdout/stderr via `Pipe`, run on background thread
- **Caption extraction:** `--write-sub --sub-lang en` for manual, `--write-auto-sub` for auto-generated
- **Audio download:** `--extract-audio --audio-format wav` for WhisperKit compatibility
- **No auto-update:** yt-dlp binary updated with app releases
- **Sandboxing:** Bundled executables within app bundle are permitted; temp files in `FileManager.default.temporaryDirectory`

## Recording Model Changes

Two new fields on the existing `Recording` model:

- **`sourceType`** — new enum: `.audioFile` (default), `.youtube`
- **`sourceURL`** — optional `String` storing the YouTube video URL (analogous to `filePath` for audio files)

For caption-only imports, `filePath` stays `nil`. For audio-fallback imports, `filePath` points to the downloaded audio in a managed temp directory.

No changes to `Transcript`, `Output`, or `Template` models.

## ProcessingCoordinator Changes

### New Entry Point

`enqueueYouTubeImport(url: String)` — kicks off the YouTubeImporter, then for each result:

1. Create a Recording with `.youtube` source type, populate metadata (title, date, sourceURL)
2. Auto-match speaker: compare YouTube channel name against existing Speaker roster names (case-insensitive, trimmed). If a match is found, assign that speaker. If no match, pre-fill the speaker name field with the channel name so the user can confirm or change
3. **If transcript text returned:** create `Transcript` model directly, set Recording status to `.generating`, jump to LLM generation stage
4. **If only audio returned:** set Recording status to `.pending`, enter normal transcription → generation pipeline

### Pipeline Modification

The existing `processNext()` gets a small check: if a pending Recording already has a Transcript attached, skip transcription and go directly to generation.

### Progress Reporting

For playlists: "Importing video 3 of 12 — [video title]"

### Error Handling

If a video in a playlist fails (private, removed, geo-blocked):
- Log the error on that video
- Skip it, continue with remaining videos
- Surface summary at end: "Imported 11 of 12 videos. 1 failed: [title] — video is private"

## UI Integration

### Import Field

A `TextField` added to the existing import area with placeholder "Paste a YouTube URL...". On paste/enter:
- Auto-detect valid YouTube URL via pattern matching (`youtube.com/watch`, `youtu.be/`, `youtube.com/playlist`)
- If valid, kick off import immediately
- If invalid, show subtle inline error

### Sidebar — Recording List

YouTube-sourced recordings display a small YouTube icon badge next to the title.

### Recording Detail View

Source URL displayed in the metadata area, styled like the original file path for audio imports. Tappable to open in the default browser.

### Playlist Progress

While importing a playlist, show progress in sidebar or toolbar: "Importing 3/12..."

## Out of Scope

- YouTube authentication or API keys
- Channel subscriptions or automatic monitoring
- Video playback within the app
- Downloading video (only audio as fallback)
- yt-dlp auto-update mechanism
- Language selection UI (defaults to English)
