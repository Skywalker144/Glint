import AppKit
import SwiftUI
import GlintCore

final class GlintPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var allowsOffscreen = false
    var onEscape: () -> Void = {}
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        allowsOffscreen ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }
    static func preferredVisibleFrame(for frame: NSRect, among areas: [NSRect]) -> NSRect? {
        let header = frame.divided(atDistance: TranslatorLayout.minimumVisibleHeight, from: .maxYEdge).slice
        func overlap(_ area: NSRect) -> (CGFloat, CGFloat) {
            let visibleHeader = area.intersection(header)
            let visibleWindow = area.intersection(frame)
            return (visibleHeader.width * visibleHeader.height, visibleWindow.width * visibleWindow.height)
        }
        return areas.filter { $0.intersects(frame) }.max { overlap($0) < overlap($1) }
    }
    static func accessibleFrame(_ frame: NSRect, in area: NSRect) -> NSRect {
        var result = frame
        result.origin.x = min(max(frame.minX, area.minX), max(area.minX, area.maxX - frame.width))
        let top = min(max(frame.maxY, area.minY + TranslatorLayout.minimumVisibleHeight), area.maxY)
        result.origin.y = top - frame.height
        return result
    }
    override func cancelOperation(_ sender: Any?) { onEscape() }
    override func performClose(_ sender: Any?) { onEscape() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape() } else { super.keyDown(with: event) }
    }
}

@MainActor
final class GlintWindowController: NSObject, NSWindowDelegate {
    let window: GlintPanel
    var pinned: () -> Bool = { false }
    var onFrameChanged: (CGRect) -> Void = { _ in }
    let translator: Bool
    private var changingFrame = false
    private var pendingHeight: CGFloat?
    private var heightUpdateScheduled = false
    private var availableHeight: CGFloat {
        if translator { return TranslatorLayout.maximumHeight }
        let area = window.screen?.visibleFrame ?? ScreenCoordinates.screen(at: NSEvent.mouseLocation).visibleFrame
        return min(720, area.height - 20)
    }
    init<Content: View>(title: String, size: CGSize, translator: Bool = false, resizable: Bool = false, root: Content) {
        self.translator = translator
        var mask: NSWindow.StyleMask = [.borderless]
        if resizable && !translator { mask.insert(.resizable) }
        window = GlintPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: mask, backing: .buffered, defer: false)
        window.allowsOffscreen = translator
        super.init()
        window.title = title; window.isOpaque = false; window.backgroundColor = .clear
        window.hasShadow = true; window.hidesOnDeactivate = false; window.isReleasedWhenClosed = false
        window.isFloatingPanel = translator; window.level = translator ? .floating : .normal
        window.collectionBehavior = translator ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.fullScreenAuxiliary]
        window.animationBehavior = .none; window.delegate = self
        window.onEscape = { [weak self] in self?.hide() }
        let hosting = NSHostingView(rootView: root.frame(maxWidth: .infinity, minHeight: translator ? 0 : nil, maxHeight: .infinity, alignment: translator ? .top : .center))
        hosting.sizingOptions = []; hosting.autoresizingMask = [.width, .height]
        window.contentView = hosting
        window.minSize = translator ? CGSize(width: AppSettings.windowWidthRange.lowerBound, height: 100) : CGSize(width: resizable ? 480 : size.width, height: 360)
        window.maxSize = translator ? CGSize(width: AppSettings.windowWidthRange.upperBound, height: TranslatorLayout.maximumHeight) : CGSize(width: resizable ? 1600 : size.width, height: 1000)
        if translator {
            window.center()
            NotificationCenter.default.addObserver(self, selector: #selector(screenParametersChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        }
    }
    func show(nearCursor: Bool = false) {
        let area = ScreenCoordinates.screen(at: NSEvent.mouseLocation).visibleFrame
        if nearCursor {
            let mouse = NSEvent.mouseLocation
            let origin = CGPoint(x: min(max(mouse.x + 16, area.minX), area.maxX - window.frame.width), y: min(max(mouse.y - window.frame.height - 12, area.minY), area.maxY - window.frame.height))
            window.setFrameOrigin(origin)
        } else if !window.isVisible && !pinned() {
            window.setFrameOrigin(CGPoint(x: area.midX - window.frame.width / 2, y: area.midY - window.frame.height / 2))
        }
        if translator { restoreAccessibleFrame() }
        NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil); window.makeMain()
    }
    @objc private func screenParametersChanged() { restoreAccessibleFrame() }
    private func restoreAccessibleFrame() {
        let frame = window.frame
        let area = GlintPanel.preferredVisibleFrame(for: frame, among: NSScreen.screens.map(\.visibleFrame))
            ?? ScreenCoordinates.screen(at: NSEvent.mouseLocation).visibleFrame
        let accessible = GlintPanel.accessibleFrame(frame, in: area)
        if accessible != frame { window.setFrame(accessible, display: true) }
    }
    func hide() { window.orderOut(nil) }
    func fitHeight(_ value: CGFloat) {
        pendingHeight = value
        guard !heightUpdateScheduled else { return }
        heightUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self, let value = self.pendingHeight else { return }
            self.heightUpdateScheduled = false; self.pendingHeight = nil
            let area = self.window.screen?.visibleFrame ?? ScreenCoordinates.screen(at: NSEvent.mouseLocation).visibleFrame
            let height = min(self.availableHeight, max(self.translator ? 100 : 360, ceil(value)))
            guard abs(self.window.frame.height - height) > 0.5 else { return }
            self.changingFrame = true
            var frame = self.window.frame
            frame.origin.y = self.translator ? frame.maxY - height : max(area.minY, frame.maxY - height)
            frame.size.height = height
            self.window.setFrame(frame, display: true); self.changingFrame = false
        }
    }
    func windowDidResignKey(_ notification: Notification) {
        if translator && !pinned() && !window.inLiveResize { hide() }
    }
    func windowDidResize(_ notification: Notification) { if !changingFrame { onFrameChanged(window.frame) } }
    func windowDidMove(_ notification: Notification) {
        if !changingFrame {
            onFrameChanged(window.frame)
        }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { hide(); return false }
}
