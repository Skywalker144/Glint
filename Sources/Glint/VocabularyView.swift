import SwiftUI
import GlintCore

private struct VocabularyRow: View {
    let entry: VocabularyEntry
    let selected: Bool
    let select: () -> Void
    @ViewState<Bool> private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Design.navRadius, style: .continuous)
        Button(action: select) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.headword).font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .primary : Theme.text)
                    .lineLimit(1).truncationMode(.tail)
                Text("\(Language.label(entry.language)) · 查询 \(entry.queryCount) 次")
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(SettingsPalette.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background {
                ZStack {
                    shape.fill(Design.accent.opacity(selected ? 0.14 : 0))
                    shape.fill(Color.primary.opacity(!selected && hovering ? 0.06 : 0))
                }
            }
            .overlay(shape.strokeBorder(Design.accent.opacity(selected ? 0.28 : 0), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .contentShape(shape)
        .onHover { hovering = $0 }
    }
}

struct VocabularyView: View {
    @Bindable var model: AppModel
    @ViewState<String> private var search = ""
    @ViewState<String> private var sort = "recent"
    @ViewState<String?> private var selected: String?
    @ViewState<VocabularyEntry?> private var pendingRemoval: VocabularyEntry?
    @ViewState<Int> private var localFocusRevision = 0
    @ViewState<Bool> private var searchFocused = false
    var filtered: [VocabularyEntry] {
        let query = search.precomposedStringWithCanonicalMapping.trimmed.lowercased()
        return model.vocabulary.filter { query.isEmpty || ($0.headword + "\n" + $0.translated).precomposedStringWithCanonicalMapping.lowercased().contains(query) }
            .sorted { sort == "queries" && $0.queryCount != $1.queryCount ? $0.queryCount > $1.queryCount : $0.createdAt > $1.createdAt }
    }
    var selectedEntry: VocabularyEntry? { filtered.first { $0.id == selected } ?? filtered.first }
    var body: some View {
        WindowCard(radius: Design.windowRadius, background: SettingsPalette.background) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("生词本").font(.system(size: 16, weight: .semibold))
                    StatusPill(text: search.isEmpty ? "\(model.vocabulary.count) 个词" : "\(filtered.count) / \(model.vocabulary.count) 个词", tint: SettingsPalette.secondary)
                    Spacer(minLength: 0)
                    Button("搜索") { localFocusRevision += 1 }.keyboardShortcut("f", modifiers: .command).hidden().frame(width: 0, height: 0)
                    IconButton(symbol: "xmark", label: "关闭生词本", action: model.closeVocabulary)
                }.padding(.horizontal, 18).padding(.vertical, 12).background(WindowDragArea())
                Rectangle().fill(Design.separator).frame(height: 1)
                GeometryReader { geometry in
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            VStack(spacing: 8) {
                                NavigationSearchField(
                                    text: $search,
                                    placeholder: "搜索单词或释义 (⌘F)",
                                    focusRevision: model.vocabularyFocusRevision + localFocusRevision,
                                    onSubmit: { if let entry = selectedEntry { model.openTranslation(entry.headword) } },
                                    onFocusChange: { searchFocused = $0 },
                                    moveSelection: moveSelection
                                ).modifier(FieldSurface(active: searchFocused))
                                ChoiceMenu(title: "排序方式", value: sort == "recent" ? "最近收藏" : "查询次数从高到低", selection: $sort) {
                                    Text("最近收藏").tag("recent"); Text("查询次数从高到低").tag("queries")
                                }
                            }.padding(12)
                            Rectangle().fill(Design.separator).frame(height: 1)
                            ScrollViewReader { reader in
                                ScrollView {
                                    LazyVStack(spacing: 4) {
                                        ForEach(filtered) { entry in
                                            VocabularyRow(entry: entry, selected: selectedEntry?.id == entry.id) {
                                                selected = entry.id
                                            }.id(entry.id)
                                        }
                                    }.padding(10)
                                }.onChange(of: selectedEntry?.id) { _, id in if let id { reader.scrollTo(id) } }
                            }
                        }.frame(width: max(220, geometry.size.width * 0.34)).background(SettingsPalette.sidebar)
                        Rectangle().fill(Design.separator).frame(width: 1)
                        ScrollView {
                            if let entry = selectedEntry {
                                VStack(alignment: .leading, spacing: 14) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                                            Text(entry.headword).font(.system(size: 24, weight: .bold)).textSelection(.enabled)
                                            StatusPill(text: Language.label(entry.language), tint: Design.accent)
                                        }
                                        if !entry.pronunciation.isEmpty {
                                            Text(entry.pronunciation).font(.system(size: 13.5)).foregroundStyle(SettingsPalette.secondary).textSelection(.enabled)
                                        }
                                        Text("收藏于 \(StoredDate.display(entry.createdAt)) · 收藏后查询 \(entry.queryCount) 次")
                                            .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(SettingsPalette.secondary)
                                    }
                                    HStack(spacing: 8) {
                                        SpeechButton(speech: model.speech, channel: "vocabulary:" + entry.id, label: "朗读单词") {
                                            model.speech.speak(entry.headword, language: entry.language, proxy: model.settings.proxy, channel: "vocabulary:" + entry.id)
                                        }
                                        CopyButton(title: "复制释义", text: { NativeMarkdown.plainText(entry.translated) })
                                        Button("在翻译窗打开") { model.openTranslation(entry.headword) }.buttonStyle(GlintButtonStyle())
                                        Spacer(minLength: 0)
                                        Button("取消收藏", role: .destructive) { pendingRemoval = entry }.buttonStyle(GlintButtonStyle())
                                    }.font(.system(size: 12))
                                    SettingsDivider()
                                    RichText(text: entry.definition).fixedSize(horizontal: false, vertical: true)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
                            } else {
                                VStack(spacing: 10) {
                                    Image(systemName: model.vocabulary.isEmpty ? "book.closed" : "magnifyingglass").font(.system(size: 26, weight: .light))
                                    Text(model.vocabulary.isEmpty ? "查词后点击 ☆，把单词收入生词本" : "没有匹配的词条").font(.system(size: 13))
                                }.foregroundStyle(SettingsPalette.secondary).frame(maxWidth: .infinity).padding(.vertical, 80)
                            }
                        }.frame(maxWidth: .infinity).background(SettingsPalette.background)
                    }
                }
                Rectangle().fill(Design.separator).frame(height: 1)
                HStack {
                    Text("↑ ↓ 切换词条 · 回车在翻译窗重查 · 查询次数从收藏后开始统计")
                        .font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                    Spacer()
                }.padding(.horizontal, 18).padding(.vertical, 9).background(SettingsPalette.background)
            }
        }.onExitCommand(perform: model.closeVocabulary)
            .onChange(of: selectedEntry?.id) { _, _ in
                if model.speech.channel.hasPrefix("vocabulary:") { model.speech.stop() }
            }
            .alert("取消收藏此词条？", isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })) {
                Button("取消", role: .cancel) { pendingRemoval = nil }
                Button("取消收藏", role: .destructive) {
                    if let entry = pendingRemoval { model.removeFavorite(entry.id) }
                    pendingRemoval = nil
                }
            } message: { Text("取消收藏「\(pendingRemoval?.headword ?? "")」会同时删除它的查询次数。") }
    }
    func moveSelection(_ offset: Int) {
        guard !filtered.isEmpty else { return }
        let index = selectedEntry.flatMap { entry in filtered.firstIndex { $0.id == entry.id } } ?? 0
        selected = filtered[min(filtered.count - 1, max(0, index + offset))].id
    }
}
