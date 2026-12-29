import AppKit

/// In-process integration test. Substitute pointer coordinates without moving the system pointer.
enum PanelChecks {
    private static func after(_ seconds: Double, run: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: run)
    }

    static func run(_ app: QuotaBar, item: NSStatusItem, panel: NSPanel, store: Store) {
        let button = item.button!
        var point = NSPoint.zero
        app.pointer = { point }
        after(0.4) {
            guard let window = button.window else { fatalError("No menu bar available") }
            let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
            let trigger = NSPoint(x: rect.midX, y: rect.midY)
            let off = NSPoint(x: -100_000, y: -100_000)
            let areas = button.trackingAreas.filter { ($0.owner as? QuotaBar) === app }
            precondition(!areas.isEmpty && areas.contains { $0.options.contains(.activeAlways) })
            precondition(rect.width > 10 && rect.height > 10)
            precondition(!panel.isVisible && !button.title.isEmpty)
            point = trigger
            app.perform(NSSelectorFromString("mouseEntered:"), with: nil)
            app.perform(NSSelectorFromString("mouseExited:"), with: nil)
            point = off
            after(0.32) {
                precondition(!panel.isVisible, "Short flyby should stay closed")
                point = trigger
                app.perform(NSSelectorFromString("mouseEntered:"), with: nil)
            }
            after(0.7) {
                precondition(panel.isVisible && !panel.isKeyWindow, "Hover opens without stealing focus")
                precondition(panel.frame.height > 395 && panel.frame.width == 376)
                precondition(panel.frame.maxY <= rect.minY + 1, "The panel must sit below the menu bar")
                precondition(window.screen?.frame.contains(panel.frame) == true)
                app.perform(NSSelectorFromString("mouseExited:"), with: nil)
                point = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
            }
            after(1.2) {
                precondition(panel.isVisible, "Move into panel")
                point = off
            }
            after(1.7) {
                precondition(!panel.isVisible, "Move away closes panel")
                button.performClick(nil)
            }
            after(2.3) {
                precondition(panel.isVisible, "Clicked panel remains visible")
                store.settings = true
            }
            after(2.6) {
                precondition(panel.frame.height > 340 && panel.frame.height < 425)
                button.performClick(nil)
            }
            after(2.9) {
                precondition(!panel.isVisible && !store.settings)
                print("Panel checks passed: hover, focus, bounds, leave, click, settings.")
                exit(0)
            }
        }
        after(8) { fatalError("Panel checks timed out") }
    }
}
