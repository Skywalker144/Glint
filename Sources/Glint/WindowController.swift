import AppKit
import SwiftUI
import GlintCore

final class GlintPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    fileprivate(set) var isTranslator = false
    var onEscape: () -> Void = {}
    var onCopyShortcut: () -> Bool = { false }
    var onCopyRawShortcut: () -> Bool = { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        guard isTranslator else { return super.constrainFrameRect(frameRect, to: screen) }
        let area = screen?.visibleFrame
            ?? Self.preferredVisibleFrame(for: frameRect, among: NSScreen.screens.map(\.visibleFrame))
            ?? ScreenCoordinates.screen(at: NSEvent.mouseLocation).visibleFrame
        return Self.accessibleFrame(frameRect, in: area)
    }
    func place(_ proposed: NSRect, on screen: NSScreen? = nil, display: Bool = true) {
        let next = constrainFrameRect(proposed, to: screen)
        if next != frame { setFrame(next, display: display) }
    }
    static func preferredVisibleFrame(for frame: NSRect, among areas: [NSRect]) -> NSRect? {
        func overlap(_ area: NSRect) -> CGFloat {
            let visible = area.intersection(frame)
            return visible.width * visible.height
        }
        return areas.filter { $0.intersects(frame) }.max { overlap($0) < overlap($1) }
    }
    static func accessibleFrame(_ frame: NSRect, in area: NSRect) -> NSRect {
        let width = min(frame.width, area.width)
        let height = min(frame.height, area.height)
        let x = min(max(frame.minX, area.minX), area.maxX - width)
        let top = min(max(frame.maxY, area.minY + height), area.maxY)
        return NSRect(x: x, y: top - height, width: width, height: height)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isTranslator, event.charactersIgnoringModifiers?.lowercased() == "c" {
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if modifiers == .command {
                if let textView = firstResponder as? NSTextView, textView.selectedRange().length > 0 {
                    return super.performKeyEquivalent(with: event)
                }
                if onCopyShortcut() { return true }
            } else if modifiers == [.command, .shift] {
                if onCopyRawShortcut() { return true }
            }
        }
        return super.performKeyEquivalent(with: event)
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
    var onShow: () -> Void = {}
    var onHide: () -> Void = {}
    private var changingFrame = false
    private var pendingHeight: CGFloat?
    private var heightUpdateScheduled = false
    private var availableHeight: CGFloat {
        if window.isTranslator { return TranslatorLayout.maximumHeight }
        let area = window.screen?.visibleFrame ?? ScreenCoordinates.screen(at: NSEvent.mouseLocation).visibleFrame
        return min(720, area.height - 20)
    }
    init<Content: View>(title: String, size: CGSize, translator: Bool = false, resizable: Bool = false, root: Content) {
        var mask: NSWindow.StyleMask = [.borderless]
        if resizable && !translator { mask.insert(.resizable) }
        window = GlintPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: mask, backing: .buffered, defer: false)
        window.isTranslator = translator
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
            NotificationCenter.default.addObserver(self, selector: #selector(screenParametersChanged(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        }
    }
    deinit { NotificationCenter.default.removeObserver(self) }
    func show(nearCursor: Bool = false) {
        if nearCursor {
            let mouse = NSEvent.mouseLocation
            var frame = window.frame
            frame.origin = CGPoint(x: mouse.x + 16, y: mouse.y - frame.height - 12)
            window.place(frame, on: ScreenCoordinates.screen(at: mouse))
        } else if !window.isVisible && !pinned() {
            let screen = ScreenCoordinates.screen(at: NSEvent.mouseLocation)
            let area = screen.visibleFrame
            var frame = window.frame
            frame.origin = CGPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2)
            window.place(frame, on: screen)
        } else if window.isTranslator {
            window.place(window.frame)
        }
        NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil); window.makeMain()
        onShow()
    }
    @objc private func screenParametersChanged(_ notification: Notification) { window.place(window.frame) }
    func hide() {
        let wasVisible = window.isVisible
        window.orderOut(nil)
        if wasVisible { onHide() }
    }
    func fitHeight(_ value: CGFloat) {
        pendingHeight = value
        guard !heightUpdateScheduled else { return }
        heightUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self, let value = self.pendingHeight else { return }
            self.heightUpdateScheduled = false; self.pendingHeight = nil
            let height = min(self.availableHeight, max(self.window.minSize.height, ceil(value)))
            guard abs(self.window.frame.height - height) > 0.5 else { return }
            self.changingFrame = true
            var frame = self.window.frame
            frame.origin.y = frame.maxY - height
            frame.size.height = height
            self.window.place(frame, on: self.window.screen)
            self.changingFrame = false
        }
    }
    func windowDidResignKey(_ notification: Notification) {
        if window.isTranslator && !pinned() && !window.inLiveResize { hide() }
    }
    func windowDidResize(_ notification: Notification) { if !changingFrame { onFrameChanged(window.frame) } }
    func windowDidMove(_ notification: Notification) {
        if !changingFrame {
            onFrameChanged(window.frame)
        }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { hide(); return false }
}
