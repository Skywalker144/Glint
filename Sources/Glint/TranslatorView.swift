import SwiftUI
import AppKit
import GlintCore

struct TranslatorHeaderHeight: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct TranslatorView: View {
    @Bindable var model: AppModel
    @ViewState<CGFloat> private var headerHeight: CGFloat = 0
    var body: some View {
        WindowCard(radius: 16, background: Theme.background) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(nsImage: MenuBarIcon.image).resizable().renderingMode(.template).foregroundStyle(Theme.text)
                            .frame(width: 16, height: 16).frame(width: 24, height: 24, alignment: .leading)
                            .allowsHitTesting(false).accessibilityHidden(true)
                        Spacer(minLength: 0)
                        IconButton(symbol: "chevron.left", label: "上一条历史 (⌘[)") { model.browseHistory(older: true) }
                            .disabled(!model.canBrowseOlder).keyboardShortcut("[", modifiers: .command)
                        IconButton(symbol: "chevron.right", label: "下一条历史 (⌘])") { model.browseHistory(older: false) }
                            .disabled(!model.canBrowseNewer).keyboardShortcut("]", modifiers: .command)
                        IconButton(symbol: "book.closed", label: "生词本", action: model.showVocabulary)
                        IconButton(symbol: "gearshape", label: "设置", action: model.showSettings)
                        IconButton(symbol: "pin", label: "钉住窗口", selected: model.settings.pinned, accentSelected: true, action: model.togglePinned)
                        IconButton(symbol: "xmark", label: "关闭 (Esc)", action: model.hideTranslator)
                    }
                    .frame(height: TranslatorLayout.dragAreaHeight)
                    .padding(.horizontal, TranslatorLayout.inset)
                    .background(WindowDragArea())
                    .padding(.top, InputHeightHandle.thickness)
                    VStack(spacing: TranslatorLayout.inset) {
                        TranslationInput(model: model)
                        HStack(spacing: 6) {
                            SpeechButton(speech: model.speech, channel: "input", label: "朗读原文", action: model.speakInput).disabled(model.input.trimmed.isEmpty)
                            languageMenu(source: true)
                            IconButton(symbol: "arrow.left.arrow.right", label: "交换语言", action: model.swapLanguages).disabled(!model.canSwap)
                            languageMenu(source: false)
                            Spacer(minLength: 0)
                            modeSwitcher
                        }.frame(height: 28)
                        if model.resultIsStale {
                            HStack {
                                Text("原文已修改，按回车重新翻译").font(.system(size: 11)).foregroundStyle(Theme.muted)
                                Spacer(minLength: 0)
                                Button("重新翻译") { model.translate() }.font(.system(size: 12)).buttonStyle(GlintButtonStyle())
                            }
                        }
                        if !model.status.isEmpty {
                            HStack(alignment: .top) {
                                Text(model.status).font(.system(size: 12)).foregroundStyle(model.failed ? Color.orange : Theme.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                if model.failed { Button("重试") { model.translate() }.buttonStyle(GlintButtonStyle()) }
                            }
                        }
                    }.padding(.horizontal, TranslatorLayout.inset)
                }.background(GeometryReader { proxy in Color.clear.preference(key: TranslatorHeaderHeight.self, value: proxy.size.height) })
                if model.streaming || !model.output.isEmpty {
                    TranslationResult(model: model, maximumHeight: TranslatorLayout.maximumHeight - headerHeight - TranslatorLayout.inset - TranslatorLayout.bottomInset)
                        .id(model.resultRevision)
                        .padding(.top, TranslatorLayout.inset)
                }
            }.padding(.bottom, TranslatorLayout.bottomInset)
            .onPreferenceChange(TranslatorHeaderHeight.self) { headerHeight = $0 }
        }.overlay(alignment: .trailing) { WindowWidthHandle().frame(width: TranslatorLayout.widthHandleWidth).padding(.vertical, 16) }.fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in Color.clear.onChange(of: proxy.size.height, initial: true) { _, height in model.resizeTranslator(height) } })
    }
    private var modeSwitcher: some View {
        let outerShape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return HStack(spacing: 2) {
            ModeSegmentButton(title: "词典", selected: model.displayMode == .dict) { model.translate(mode: .dict) }
                .disabled(!model.supportsDictionary).help(model.supportsDictionary ? "查询词典" : "词典需要 AI 翻译引擎")
            ModeSegmentButton(title: "翻译", selected: model.displayMode == .translate) { model.translate(mode: .translate) }
        }
        .padding(2)
        .background(Design.subtle, in: outerShape)
        .overlay(outerShape.strokeBorder(Design.border, lineWidth: 1))
    }
    @ViewBuilder func languageMenu(source isSource: Bool) -> some View {
        let selected = isSource ? model.overrides.source : model.overrides.target
        let detected = isSource ? model.source : model.target
        let label = Catalog.languages.first { $0.code == selected }.map { $0.shortLabel ?? $0.label }
            ?? (Language.valid(detected) ? "自动 · " + Language.label(detected).prefix(1) : "自动")
        ChoiceMenu(title: isSource ? "原文语言" : "译文语言", value: label, selection: Binding(get: { selected }, set: { value in
            if isSource {
                if !value.isEmpty && value == model.overrides.target { model.overrides.target = model.overrides.source }
                model.overrides.source = value
            } else {
                if !value.isEmpty && value == model.overrides.source { model.overrides.source = model.overrides.target }
                model.overrides.target = value
            }
            model.translate()
        }), compact: true) {
            Text("自动").tag("")
            Divider()
            ForEach(Catalog.languages) { Text($0.label).tag($0.code) }
        }.help((isSource ? "原文语言：" : "译文语言：") + Language.label(selected.isEmpty ? detected : selected))
    }
}

private struct ModeSegmentButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState<Bool> private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let activeHover = enabled && hovering && !selected
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: selected ? .medium : .regular))
                .foregroundStyle(selected || activeHover ? Theme.text : Theme.muted)
                .frame(width: 40, height: 22)
                .background {
                    ZStack {
                        if selected { shape.fill(Design.segmentActive) }
                        shape.fill(Color.primary.opacity(activeHover ? 0.05 : 0))
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: activeHover)
                }
                .overlay(shape.strokeBorder(Color.primary.opacity(selected ? 0.12 : 0), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .contentShape(shape)
        .onHover { hovering = $0 }
    }
}
