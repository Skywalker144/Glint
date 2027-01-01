import SwiftUI
import AppKit

struct NavigationSearchField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    var focusRevision: Int = 0
    var onSubmit: () -> Void = {}
    let moveSelection: (Int) -> Void
    final class SearchField: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { DispatchQueue.main.async { window.makeFirstResponder(self) } }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> SearchField {
        let view = SearchField()
        view.isBordered = false; view.drawsBackground = false; view.focusRingType = .none
        view.font = .systemFont(ofSize: 12.5); view.delegate = context.coordinator
        return view
    }
    func updateNSView(_ view: SearchField, context: Context) {
        context.coordinator.parent = self; view.placeholderString = placeholder
        if view.stringValue != text { view.stringValue = text }
        view.setAccessibilityLabel(placeholder)
        if context.coordinator.focusRevision != focusRevision {
            context.coordinator.focusRevision = focusRevision
            DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NavigationSearchField
        var focusRevision = 0
        init(_ parent: NavigationSearchField) { self.parent = parent }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { parent.text = field.stringValue }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.moveDown(_:)) { parent.moveSelection(1); return true }
            if commandSelector == #selector(NSResponder.moveUp(_:)) { parent.moveSelection(-1); return true }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) { parent.onSubmit(); return true }
            return false
        }
    }
}

struct CopyButton: View {
    let title: String
    let text: () -> String
    var externalPulse: Int = 0
    @ViewState<Int> private var copyRevision = 0
    @ViewState<Bool> private var copied = false
    init(title: String, text: @escaping () -> String, externalPulse: Int = 0) {
        self.title = title; self.text = text; self.externalPulse = externalPulse
    }
    init(title: String, text: String, externalPulse: Int = 0) {
        self.title = title; self.text = { text }; self.externalPulse = externalPulse
    }
    var body: some View {
        Button { AppModel.copy(text()); copied = true; copyRevision += 1 } label: {
            ZStack {
                Text(title).opacity(copied ? 0 : 1)
                Text("已复制").opacity(copied ? 1 : 0)
            }
        }
            .buttonStyle(GlintButtonStyle()).font(.system(size: 12))
            .accessibilityLabel(copied ? "已复制" : title)
            .task(id: copyRevision) {
                guard copyRevision > 0 else { return }
                do { try await Task.sleep(for: .seconds(1.2)); copied = false } catch {}
            }
            .onChange(of: externalPulse) { _, next in
                guard next > 0 else { return }
                copied = true; copyRevision += 1
            }
    }
}

struct ControlSurface: ViewModifier {
    var active = false
    var hovering = false
    var radius: CGFloat = Design.controlRadius
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState<Bool> private var hovered = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let fill: Color = hovering || hovered
            ? (compact ? Theme.hover : Design.hover)
            : (compact ? Theme.surface : SettingsPalette.control)
        content
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(active ? SettingsPalette.focus.opacity(0.75) : (compact ? Theme.border : SettingsPalette.border), lineWidth: active ? 1.5 : 1))
            .shadow(color: active ? SettingsPalette.focus.opacity(0.14) : .clear, radius: 3)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: active)
            .onHover { hovered = $0 }
    }
}

struct SettingsButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Design.controlRadius, style: .continuous)
        let destructive = configuration.role == .destructive
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(destructive ? Color.red : Theme.text)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .modifier(ControlSurface(hovering: configuration.isPressed))
            .scaleEffect(enabled && configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(shape)
    }
}

struct SettingsTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<_Label>) -> some View {
        configuration.textFieldStyle(.plain).modifier(FieldSurface())
    }
}

struct FieldSurface: ViewModifier {
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .font(.system(size: 12.5))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .modifier(ControlSurface(active: focused))
            .opacity(enabled ? 1 : 0.45)
    }
}

struct SecretField: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool
    @ViewState<Bool> private var revealed = false

    var body: some View {
        HStack(spacing: 4) {
            Group {
                if revealed { TextField(placeholder, text: $text) }
                else { SecureField(placeholder, text: $text) }
            }
            .textFieldStyle(.plain).focused($focused)
            .accessibilityLabel("API Key")
            Button { revealed.toggle() } label: {
                Image(systemName: revealed ? "eye.slash" : "eye")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SettingsPalette.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help(revealed ? "隐藏 API Key" : "显示 API Key")
            .accessibilityLabel(revealed ? "隐藏 API Key" : "显示 API Key")
        }
        .font(.system(size: 12.5))
        .padding(.leading, 10).padding(.trailing, 4)
        .frame(height: 32)
        .modifier(ControlSurface(active: focused))
    }
}

struct ChoiceMenu<Value: Hashable, Options: View>: View {
    let title: String
    let value: String
    @Binding var selection: Value
    var compact = false
    @ViewBuilder var options: Options
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Menu {
            Picker(title, selection: $selection) { options }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: compact ? 4 : 8) {
                Text(value).lineLimit(1)
                if !compact { Spacer(minLength: 0) }
                Image(systemName: "chevron.down").font(.system(size: compact ? 8 : 9, weight: .semibold)).foregroundStyle(Theme.muted).accessibilityHidden(true)
            }
            .font(.system(size: 12, weight: compact ? .regular : .medium))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, compact ? 7 : 10)
            .frame(height: compact ? 24 : 30)
            .modifier(ControlSurface(radius: compact ? 7 : Design.controlRadius, compact: compact))
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize(horizontal: compact, vertical: true)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(title).accessibilityValue(value)
    }
}

struct ModelPicker: View {
    @Binding var value: String
    let items: [String]
    @FocusState private var focused: Bool
    @ViewState<Bool> private var showingPopover = false
    @ViewState<String> private var filter = ""

    private var filtered: [String] {
        let query = filter.trimmed.lowercased()
        return query.isEmpty ? items : items.filter { $0.lowercased().contains(query) }
    }

    var body: some View {
        HStack(spacing: 0) {
            TextField("模型名", text: $value).textFieldStyle(.plain).focused($focused)
                .padding(.leading, 10).accessibilityLabel("模型")
            if items.count > 12 {
                Button { filter = ""; showingPopover.toggle() } label: {
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.muted).frame(width: 28, height: 30)
                }
                .buttonStyle(.plain).accessibilityLabel("选择模型")
                .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
                    VStack(spacing: 8) {
                        TextField("筛选 \(items.count) 个模型…", text: $filter).textFieldStyle(SettingsTextFieldStyle())
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(filtered, id: \.self) { item in
                                    Button {
                                        value = item
                                        showingPopover = false
                                    } label: {
                                        HStack {
                                            Text(item).font(.system(size: 12)).lineLimit(1)
                                            Spacer(minLength: 0)
                                            if item == value { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Design.accent) }
                                        }
                                        .padding(.horizontal, 8).padding(.vertical, 5)
                                        .background(item == value ? Design.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }.frame(height: 240)
                    }.padding(10).frame(width: 320)
                }
            } else {
                Menu {
                    ForEach(items, id: \.self) { item in
                        Button(item) { value = item }
                    }
                } label: {
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.muted).opacity(items.isEmpty ? 0.3 : 1).frame(width: 28, height: 30)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .disabled(items.isEmpty).accessibilityLabel("选择模型")
            }
        }
        .font(.system(size: 12.5)).frame(height: 32)
        .modifier(ControlSurface(active: focused))
    }
}

struct PromptEditor: View {
    let title: String
    @Binding var text: String
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        TextEditor(text: $text).font(.system(size: 12.5)).scrollContentBackground(.hidden)
            .focused($focused).padding(10).frame(height: 150)
            .modifier(ControlSurface(active: focused, radius: 12))
            .opacity(enabled ? 1 : 0.45)
            .accessibilityLabel(title)
    }
}

struct SettingsRow<Accessory: View>: View {
    let title: String
    var detail = ""
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                }
            }
            Spacer(minLength: 12)
            accessory
        }.frame(minHeight: 32)
    }
}

struct PermissionBadge: View {
    let granted: Bool

    var body: some View {
        StatusPill(text: granted ? "已授权" : "未授权", symbol: granted ? "checkmark.circle.fill" : "exclamationmark.circle", tint: granted ? .green : .orange)
    }
}
