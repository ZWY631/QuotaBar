import AppKit
import SwiftUI
import Combine
import UserNotifications

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class PanelHost: NSHostingView<PanelView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@main
final class QuotaBar: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = QuotaBar()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    #if PANEL_TEST
    private let store = Store(previewAt: Date())
    #else
    private let store = Store()
    #endif
    private var item: NSStatusItem!
    private var panel: FloatingPanel!
    private var host: PanelHost!
    private var changes: AnyCancellable?
    private var monitors = [Any]()
    private var hoverTask: DispatchWorkItem?
    private var leaveTimer: Timer?
    private var outsideSince: TimeInterval?
    private var held = false
    private var dirty = false
    private var lastSymbol = ""
    var pointer: () -> NSPoint = { NSEvent.mouseLocation }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if !PANEL_TEST
        UNUserNotificationCenter.current().delegate = self
        #endif
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(statusClick)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let tracking = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                      owner: self, userInfo: nil)
        button.addTrackingArea(tracking)
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: Store.width, height: 380),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.animationBehavior = .none
        host = PanelHost(rootView: PanelView(store: store, openDashboard: { [weak self] in
            self?.dismiss()
            NSWorkspace.shared.open(URL(string: "https://chatgpt.com/codex/settings/usage")!)
        }, openSettings: { [weak self] in self?.showSettings() },
        quit: { NSApp.terminate(nil) }))
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentView = host
        changes = store.objectWillChange.sink { [weak self] in self?.scheduleDisplay() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(wake),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(wake),
            name: NSNotification.Name.NSSystemClockDidChange, object: nil)
        store.refresh()
        updateDisplay()
        #if PANEL_TEST
        PanelChecks.run(self, item: item, panel: panel, store: store)
        #endif
    }

    private func scheduleDisplay() {
        guard !dirty else { return }
        dirty = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.dirty = false
            self.updateDisplay()
        }
    }

    private func updateDisplay() {
        guard let button = item.button else { return }
        let symbol = store.failure != nil || store.expired ? "exclamationmark.triangle" :
            (store.low ? "exclamationmark.circle.fill" : "gauge.with.needle")
        if symbol != lastSymbol {
            let base = NSImage(systemSymbolName: symbol, accessibilityDescription: "QuotaBar")
                ?? NSImage(systemSymbolName: "speedometer", accessibilityDescription: "QuotaBar")
            let image = base?
                .withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
            image?.isTemplate = true
            button.image = image
            lastSymbol = symbol
        }
        if button.title != store.statusTitle { button.title = store.statusTitle }
        button.setAccessibilityLabel(store.statusDescription)
        if panel.isVisible { position() }
    }

    private var anchor: NSRect? {
        guard let button = item.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    private func position() {
        guard let anchor, let screen = item.button?.window?.screen ?? NSScreen.main else { return }
        let height = ceil(host.fittingSize.height)
        let edge = screen.frame
        let x = min(edge.maxX - Store.width - 8, max(edge.minX + 8, anchor.midX - Store.width / 2))
        let y = max(edge.minY + 6, anchor.minY - height - 6)
        let frame = NSRect(x: round(x), y: round(y), width: Store.width, height: height)
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
    }

    @objc(mouseEntered:) private func mouseEntered(with event: NSEvent?) {
        guard store.hover, !panel.isVisible else { return }
        hoverTask?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self, !self.panel.isVisible, self.store.hover,
                  self.anchor?.contains(self.pointer()) == true else { return }
            self.show(held: false)
        }
        hoverTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.19, execute: task)
    }

    @objc(mouseExited:) private func mouseExited(with event: NSEvent?) { hoverTask?.cancel() }

    @objc private func statusClick() {
        hoverTask?.cancel()
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            showSettings()
        } else if panel.isVisible && held {
            dismiss()
        } else {
            show(held: true)
        }
    }

    private func showSettings() {
        store.checkLoginItem()
        store.settings = true
        show(held: true)
    }

    private func show(held: Bool) {
        self.held = held
        if !panel.isVisible {
            store.setVisible(true)
            position()
            panel.orderFrontRegardless()
            installMonitors()
            scheduleDisplay()
        }
        leaveTimer?.invalidate()
        outsideSince = nil
        if held {
            panel.makeKey()
        } else {
            // Check only while the hover panel is visible. The grace period bridges the gap below the menu bar.
            leaveTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let self else { return }
                let point = self.pointer()
                if self.panel.frame.insetBy(dx: -3, dy: -5).contains(point) ||
                    self.anchor?.insetBy(dx: -3, dy: -6).contains(point) == true {
                    self.outsideSince = nil
                } else if let since = self.outsideSince {
                    if ProcessInfo.processInfo.systemUptime - since > 0.22 { self.dismiss() }
                } else {
                    self.outsideSince = ProcessInfo.processInfo.systemUptime
                }
            }
        }
    }

    private func installMonitors() {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            self?.dismiss()
        }) { monitors.append(outside) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [clicks, .keyDown], handler: { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 { self.dismiss(); return nil }
                if event.modifierFlags.contains(.command) {
                    switch event.charactersIgnoringModifiers {
                    case "r": self.store.refresh(); return nil
                    case ",": self.showSettings(); return nil
                    case "q": NSApp.terminate(nil); return nil
                    default: break
                    }
                }
            } else if event.window === self.panel {
                if !self.held { self.show(held: true) }
            } else if event.window !== self.item.button?.window, !self.store.settings {
                self.dismiss()
            }
            return event
        }) { monitors.append(local) }
    }

    private func dismiss() {
        hoverTask?.cancel()
        leaveTimer?.invalidate()
        leaveTimer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        held = false
        panel.orderOut(nil)
        store.setVisible(false)
        store.settings = false
        store.note = nil
    }

    @objc private func wake() { store.wake() }
    @objc private func spaceChanged() { dismiss() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if panel != nil { show(held: true) }
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
