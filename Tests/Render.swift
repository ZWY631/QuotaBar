import SwiftUI

/// Export the real panel with a fixed, synthetic report. Never contact the user's account.
@main
struct Preview {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.applicationIconImage = NSImage(contentsOfFile: ".build/QuotaBar.iconset/icon_256x256.png")!
        var calendar = Calendar.current
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: 2027, month: 4, day: 12, hour: 14, minute: 26))!
        let store = Store(previewAt: date)
        for (output, dark, settings, language) in [("light", false, false, "zh"), ("dark", true, false, "zh"),
                                                ("settings", false, true, "zh"), ("english", false, false, "en")] {
            UserDefaults.standard.setVolatileDomain(["language": language], forName: UserDefaults.argumentDomain)
            store.settings = settings
            let view = PanelView(store: store, openDashboard: {}, openSettings: {}, quit: {})
                .environment(\.colorScheme, dark ? .dark : .light)
            let host = NSHostingView(rootView: view)
            host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let size = host.fittingSize
            host.frame = NSRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.backgroundColor = .clear
            window.isOpaque = false
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(ceil(size.height) * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = NSSize(width: size.width, height: ceil(size.height))
            host.cacheDisplay(in: host.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Docs/\(output).png"))
            print(output, size)
        }
    }
}
