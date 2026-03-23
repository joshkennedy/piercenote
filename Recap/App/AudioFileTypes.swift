import UniformTypeIdentifiers

/// Supported audio file types for import and drag-and-drop.
enum AudioFileTypes {
    static let supportedExtensions: Set<String> = ["mp3", "wav", "m4a", "flac", "aac", "aiff", "ogg", "webm", "wma"]

    static let supportedContentTypes: [UTType] = [
        .mp3, .wav, .aiff, .mpeg4Audio,
        UTType("public.flac") ?? .audio,
        UTType("public.aac-audio") ?? .audio,
        UTType("org.xiph.ogg-audio") ?? .audio,
        .audio,
    ]

    static func isSupported(url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }
}
