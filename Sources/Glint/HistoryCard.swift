import SwiftUI
import GlintCore

struct HistoryCard: View {
    let item: HistoryItem
    let retranslate: () -> Void
    let remove: () -> Void
    @ViewState<Bool> private var expanded = false
    private var plainTranslated: String { NativeMarkdown.plainText(item.translated) }
    private var expandable: Bool {
        item.original.contains("\n") || item.original.count > 56 || plainTranslated.components(separatedBy: "\n").count > 2 || plainTranslated.count > 100
    }
    private var engineLabel: String { Provider.find(item.engine)?.label ?? item.engine }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Design.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(Language.label(item.source) + " → " + Language.label(item.target))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(SettingsPalette.secondary)
                Text(engineLabel)
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(SettingsPalette.secondary)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Design.subtle, in: Capsule())
                Spacer()
                Text(StoredDate.display(item.createdAt, time: true))
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(SettingsPalette.secondary)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(item.original).font(.system(size: 12)).foregroundStyle(SettingsPalette.secondary)
                    .lineLimit(expanded ? nil : 1).textSelection(.enabled)
                Text(plainTranslated).font(.system(size: 13.5)).lineLimit(expanded ? nil : 2).textSelection(.enabled)
            }
            HStack(spacing: 4) {
                if expandable {
                    Button(expanded ? "收起" : "展开全文") { expanded.toggle() }
                }
                Spacer(minLength: 0)
                CopyButton(title: "复制原文", text: { item.original })
                CopyButton(title: "复制译文", text: { NativeMarkdown.plainText(item.translated) })
                Button("重新翻译", action: retranslate)
                Button(role: .destructive, action: remove) {
                    Image(systemName: "trash").font(.system(size: 11.5)).frame(width: 24, height: 24)
                }.buttonStyle(GlintButtonStyle(horizontalPadding: 0, verticalPadding: 0)).help("删除此记录").accessibilityLabel("删除此记录")
            }.font(.system(size: 11.5)).buttonStyle(GlintButtonStyle()).padding(.leading, -7)
        }.padding(Design.cardPadding).background(SettingsPalette.card, in: shape)
            .overlay(shape.strokeBorder(SettingsPalette.border, lineWidth: 1))
    }
}
