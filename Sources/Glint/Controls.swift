import SwiftUI
import AppKit

struct NavigationSearchField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    var focusRevision: Int = 0
    var onSubmit: () -> Void = {}
    var onFocusChange: (Bool) -> Void = { _ in }
    let moveSelection: (Int) -> Void
    final class SearchField: NSTextField {
        var onFocusChange: (Bool) -> Void = { _ in }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { DispatchQueue.main.async { window.makeFirstResponder(self) } }
        }
        override func becomeFirstResponder() -> Bool {
            let became = super.becomeFirstResponder()
            if became { onFocusChange(true) }
            return became
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> SearchField {
        let view = SearchField()
        view.isBordered = false; view.drawsBackground = false; view.focusRingType = .none
        view.font = .systemFont(ofSize: 12.5); view.delegate = context.coordinator
        view.onFocusChange = { [weak coordinator = context.coordinator] focused in coordinator?.notifyFocus(focused) }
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
        func notifyFocus(_ focused: Bool) {
            DispatchQueue.main.async { self.parent.onFocusChange(focused) }
        }
        func controlTextDidBeginEditing(_ notification: Notification) { notifyFocus(true) }
        func controlTextDidEndEditing(_ notification: Notification) { notifyFocus(false) }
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
            .buttonStyle(GlintButtonStyle())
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
    var pressed = false
    var interactive = false
    var destructive = false
    var radius: CGFloat = Design.controlRadius
    var compact = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState<Bool> private var hovered = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let activeHover = enabled && hovered
        let activePress = enabled && pressed
        let tint: Color = destructive
            ? Color.red.opacity(activePress ? 0.16 : activeHover ? 0.09 : 0)
            : Color.primary.opacity(
                interactive
                    ? (activePress ? (compact ? 0.07 : 0.11) : activeHover ? (compact ? 0.035 : 0.06) : 0)
                    : 0
            )
        let borderColor: Color = active
            ? SettingsPalette.focus.opacity(0.8)
            : destructive && (activeHover || activePress)
                ? Color.red.opacity(0.35)
                : Color.primary.opacity(activeHover ? (compact ? 0.16 : 0.15) : (compact ? 0.1 : 0.09))
        content
            .background {
                ZStack {
                    shape.fill(compact ? Theme.surface : SettingsPalette.control)
                    shape.fill(tint)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: activeHover)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: activePress)
            }
            .overlay {
                shape.strokeBorder(borderColor, lineWidth: active ? 1.5 : 1)
                    .overlay {
                        if active {
                            shape.stroke(SettingsPalette.focus.opacity(0.18), lineWidth: 3)
                        }
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: active)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: activeHover)
            }
            .contentShape(shape)
            .onHover { hovered = $0 }
    }
}

struct SettingsButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Design.controlRadius, style: .continuous)
        let destructive = configuration.role == .destructive
        let activePress = enabled && configuration.isPressed
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(destructive ? Color.red : Theme.text)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .modifier(ControlSurface(pressed: activePress, interactive: true, destructive: destructive))
            .scaleEffect(activePress && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: activePress)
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
    var active = false
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .font(.system(size: 12.5))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .modifier(ControlSurface(active: focused || active))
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
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(GlintButtonStyle(horizontalPadding: 0, verticalPadding: 0))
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
            .modifier(ControlSurface(interactive: true, radius: compact ? 7 : Design.controlRadius, compact: compact))
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize(horizontal: compact, vertical: true)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(title).accessibilityValue(value)
    }
}

private struct ModelOptionRow: View {
    let item: String
    let selected: Bool
    let select: () -> Void
    @ViewState<Bool> private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Button(action: select) {
            HStack {
                Text(item).font(.system(size: 12)).lineLimit(1)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Design.accent) }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background {
                ZStack {
                    shape.fill(Design.accent.opacity(selected ? 0.12 : 0))
                    shape.fill(Color.primary.opacity(!selected && hovering ? 0.06 : 0))
                }
            }
        }
        .buttonStyle(.plain)
        .contentShape(shape)
        .onHover { hovering = $0 }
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
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(GlintButtonStyle(horizontalPadding: 0, verticalPadding: 0))
                .padding(.trailing, 4)
                .accessibilityLabel("选择模型")
                .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
                    VStack(spacing: 8) {
                        TextField("筛选 \(items.count) 个模型…", text: $filter).textFieldStyle(SettingsTextFieldStyle())
                        ScrollView {
                            if filtered.isEmpty {
                                Text("无匹配模型").font(.system(size: 12)).foregroundStyle(SettingsPalette.secondary)
                                    .frame(maxWidth: .infinity).padding(.vertical, 48)
                            } else {
                                LazyVStack(alignment: .leading, spacing: 2) {
                                    ForEach(filtered, id: \.self) { item in
                                        ModelOptionRow(item: item, selected: item == value) {
                                            value = item
                                            showingPopover = false
                                        }
                                    }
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
                        .contentShape(Rectangle())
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
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                }
            }.opacity(enabled ? 1 : 0.45)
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
