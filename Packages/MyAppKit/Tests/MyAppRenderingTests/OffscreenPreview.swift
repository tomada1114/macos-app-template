import AppKit
import SwiftUI
import Testing

/// Render fixture data only. No app launch, desktop capture or window hierarchy.
@MainActor
enum OffscreenPreview {
    private static let scale: CGFloat = 2

    static func write(_ view: some View, named name: String, to directory: URL) throws -> [Data] {
        let light = try png(view, scheme: .light)
        let dark = try png(view, scheme: .dark)
        #expect(light != dark, "Identical light and dark previews for \(name)")
        try light.write(to: directory.appending(path: "\(name)-light.png"), options: .atomic)
        try dark.write(to: directory.appending(path: "\(name)-dark.png"), options: .atomic)
        return [light, dark]
    }

    private static func png(_ view: some View, scheme: ColorScheme) throws -> Data {
        let renderer = ImageRenderer(
            content: view
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, scheme),
        )
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }
}
