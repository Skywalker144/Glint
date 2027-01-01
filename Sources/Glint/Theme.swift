import SwiftUI
import AppKit
import GlintCore

typealias ViewState<Value> = SwiftUI.State<Value>

extension NSColor {
    static func adaptive(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
        }
    }
}

enum Design {
    static let background = Color(nsColor: .windowBackgroundColor)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let segmentActive = Color(nsColor: .adaptive(0xffffff, 0x34343a))
    static let subtle = Color.primary.opacity(0.05)
    static let hover = Color.primary.opacity(0.06)
    static let pressed = Color.primary.opacity(0.11)
    static let border = Color.primary.opacity(0.09)
    static let panelStroke = Color.primary.opacity(0.14)
    static let separator = Color.primary.opacity(0.08)
    static let accent = Color.accentColor

    static let windowRadius: CGFloat = 18
    static let cardRadius: CGFloat = 16
    static let cardPadding: CGFloat = 16
    static let cardCompactPadding: CGFloat = 12
    static let controlRadius: CGFloat = 9
    static let navRadius: CGFloat = 10

    static func concentricRadius(outer: CGFloat, inset: CGFloat) -> CGFloat {
        max(4, outer - inset)
    }
}

enum Theme {
    static let background = Color(nsColor: .adaptive(0xffffff, 0x1e1e21))
    static let surface = Color.primary.opacity(0.05)
    static let hover = Color.primary.opacity(0.07)
    static let pressed = Color.primary.opacity(0.12)
    static let text = Color(nsColor: .labelColor)
    static let muted = Color(nsColor: .secondaryLabelColor)
    static let border = Color.primary.opacity(0.1)
    static let card = Color(nsColor: .controlBackgroundColor)
}

enum TranslatorLayout {
    static let maximumHeight: CGFloat = 600
    static let dragAreaHeight: CGFloat = 24
    static let inset: CGFloat = 10
    static let widthHandleWidth: CGFloat = 6
    static let resultInset: CGFloat = 15
    static let resultFooterSpacing: CGFloat = 6
    static let bottomInset: CGFloat = 6
    static let footerHeight: CGFloat = 28
}

class OverlayScrollView: NSScrollView {
    override var scrollerStyle: NSScroller.Style {
        get { super.scrollerStyle }
        set { super.scrollerStyle = .overlay }
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        drawsBackground = false; verticalScroller = ThinScroller(); hasVerticalScroller = true; autohidesScrollers = true
        verticalScroller?.controlSize = .small
        scrollerStyle = .overlay
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class ThinScroller: NSScroller {
    var knobFrame: NSRect {
        let knob = rect(for: .knob).insetBy(dx: 0, dy: 2)
        return NSRect(x: bounds.maxX - 5, y: knob.minY, width: 3, height: knob.height)
    }
    override class var isCompatibleWithOverlayScrollers: Bool { true }
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}
    override func drawKnob() {
        let knob = knobFrame
        guard knob.height > 0 else { return }
        NSColor.secondaryLabelColor.withAlphaComponent(0.35).setFill()
        NSBezierPath(roundedRect: knob, xRadius: 1.5, yRadius: 1.5).fill()
    }
}

struct GlintButtonStyle: ButtonStyle {
    var selected = false
    var accentSelected = false
    var horizontalPadding: CGFloat = 7
    var verticalPadding: CGFloat = 4
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState<Bool> private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        let destructive = configuration.role == .destructive
        let activeHover = enabled && hovering
        let activePress = enabled && configuration.isPressed
        let foreground: Color = destructive
            ? (activeHover || activePress ? Color.red : Color.red.opacity(0.85))
            : (selected && accentSelected ? Design.accent : (selected || activeHover || activePress ? Theme.text : Theme.muted))
        let background: Color = destructive
            ? Color.red.opacity(activePress ? 0.16 : activeHover ? 0.1 : 0)
            : (selected && accentSelected
                ? Design.accent.opacity(activePress ? 0.2 : activeHover ? 0.16 : 0.13)
                : Color.primary.opacity(activePress ? 0.12 : selected || activeHover ? 0.07 : 0))
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        configuration.label
            .foregroundStyle(foreground)
            .padding(.horizontal, horizontalPadding).padding(.vertical, verticalPadding)
            .background {
                shape.fill(background)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: activeHover)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: activePress)
            }
            .scaleEffect(activePress && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: activePress)
            .opacity(enabled ? 1 : 0.35)
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    var selected = false
    var accentSelected = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .regular)).frame(width: 24, height: 24)
        }
        .buttonStyle(GlintButtonStyle(selected: selected, accentSelected: accentSelected, horizontalPadding: 0, verticalPadding: 0))
        .help(label).accessibilityLabel(label)
    }
}

struct WindowCard<Content: View>: View {
    var radius: CGFloat = 16
    var background: Color = Theme.background
    @ViewBuilder var content: Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.font(.system(size: 13)).foregroundStyle(Theme.text)
            .background(background)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Design.panelStroke, lineWidth: 1))
    }
}

struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        private var drag: (x: CGFloat, top: CGFloat, pointer: NSPoint)?
        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            guard (window as? GlintPanel)?.isTranslator == true else { window.performDrag(with: event); return }
            drag = (window.frame.minX, window.frame.maxY, window.convertPoint(toScreen: event.locationInWindow))
        }
        override func mouseDragged(with event: NSEvent) {
            guard let window = window as? GlintPanel, let drag else { return }
            let pointer = window.convertPoint(toScreen: event.locationInWindow)
            var frame = window.frame
            frame.origin = NSPoint(x: drag.x + pointer.x - drag.pointer.x, y: drag.top + pointer.y - drag.pointer.y - frame.height)
            window.place(frame, on: ScreenCoordinates.screen(at: pointer))
        }
        override func mouseUp(with event: NSEvent) { drag = nil }
    }
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}
}

struct WindowWidthHandle: NSViewRepresentable {
    final class Handle: NSView {
        private var hovering = false
        private var drag: (width: CGFloat, pointerX: CGFloat, top: CGFloat)?
        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
        override func cursorUpdate(with event: NSEvent) { NSCursor.resizeLeftRight.set() }
        override func updateTrackingAreas() {
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .cursorUpdate, .inVisibleRect], owner: self))
            super.updateTrackingAreas()
        }
        override func mouseEntered(with event: NSEvent) { hovering = true; NSCursor.resizeLeftRight.set(); needsDisplay = true }
        override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }
        override func draw(_ dirtyRect: NSRect) {
            if hovering { NSColor.secondaryLabelColor.withAlphaComponent(0.55).setFill(); NSBezierPath(roundedRect: CGRect(x: 2, y: bounds.midY - 12, width: 2, height: 24), xRadius: 1, yRadius: 1).fill() }
        }
        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            drag = (window.frame.width, window.convertPoint(toScreen: event.locationInWindow).x, window.frame.maxY)
        }
        override func mouseDragged(with event: NSEvent) {
            guard let window = window as? GlintPanel, let drag else { return }
            var frame = window.frame
            frame.size.width = min(AppSettings.windowWidthRange.upperBound, max(AppSettings.windowWidthRange.lowerBound, drag.width + window.convertPoint(toScreen: event.locationInWindow).x - drag.pointerX))
            frame.origin.y = drag.top - frame.height
            window.place(frame, on: window.screen)
        }
        override func mouseUp(with event: NSEvent) { drag = nil }
    }
    func makeNSView(context: Context) -> Handle {
        let view = Handle()
        view.toolTip = "拖动调整窗口宽度"
        return view
    }
    func updateNSView(_ view: Handle, context: Context) {}
}
