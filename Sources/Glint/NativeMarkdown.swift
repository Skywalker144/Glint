import AppKit
import SwiftUI
import Markdown
import SwiftMath
import GlintCore

final class MathAttachment: NSTextAttachment {
    let source: String
    init(source: String, image: NSImage) {
        self.source = source
        super.init(data: nil, ofType: nil)
        self.image = image
        bounds = NSRect(x: 0, y: -3, width: image.size.width, height: image.size.height)
    }
    required init?(coder: NSCoder) { nil }
}

@MainActor
enum NativeMarkdown {
    private static let mathPattern = #"(?<!\\)(\$\$)([\s\S]+?)\$\$|(?<![\\$])\$(?!\s)([^\n$]*?\S)\$(?![0-9$])"#

    private static func extractEquations(_ source: String) -> (input: String, equations: [String: (String, Bool)]) {
        var equations: [String: (String, Bool)] = [:]
        var input = source
        if let regex = try? NSRegularExpression(pattern: mathPattern) {
            let matches = regex.matches(in: source, range: NSRange(source.startIndex..., in: source))
            for (index, match) in matches.enumerated().reversed() {
                guard let range = Range(match.range, in: input) else { continue }
                let display = match.range(at: 2).location != NSNotFound
                guard let contentRange = Range(match.range(at: display ? 2 : 3), in: source) else { continue }
                let token = "GLINTMATHTOKEN\(index)END"
                equations[token] = (String(source[contentRange]), display)
                input.replaceSubrange(range, with: token)
            }
        }
        return (input, equations)
    }

    private static func restoreEquations(_ value: String, equations: [String: (String, Bool)], includeDelimiters: Bool) -> String {
        equations.reduce(value) { result, pair in
            let replacement = includeDelimiters ? (pair.value.1 ? "$$" : "$") + pair.value.0 + (pair.value.1 ? "$$" : "$") : pair.value.0
            return result.replacingOccurrences(of: pair.key, with: replacement)
        }
    }

    static func render(_ source: String, fontSize: CGFloat = 14, width: CGFloat = 400) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.paragraphSpacing = 6
        let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: fontSize), .foregroundColor: NSColor.adaptive(0x1a1a1a, 0xf2f2f5), .paragraphStyle: paragraph]
        let extracted = extractEquations(source)
        let equations = extracted.equations
        let input = extracted.input
        func text(_ value: String, _ attrs: [NSAttributedString.Key: Any]) -> NSMutableAttributedString {
            let result = NSMutableAttributedString(string: value, attributes: attrs)
            for (token, equation) in equations {
                let range = (result.string as NSString).range(of: token)
                guard range.location != NSNotFound else { continue }
                let color = NSColor.adaptive(0x1a1a1a, 0xf2f2f5)
                let math = MTMathImage(latex: equation.0, fontSize: fontSize + (equation.1 ? 2 : 0), textColor: color, labelMode: equation.1 ? .display : .text)
                let (_, image) = math.asImage()
                if let image {
                    let attachment = MathAttachment(source: equation.0, image: image)
                    if image.size.width > width { let scale = width / image.size.width; attachment.bounds.size = NSSize(width: width, height: image.size.height * scale) }
                    result.replaceCharacters(in: range, with: NSAttributedString(attachment: attachment))
                } else { result.replaceCharacters(in: range, with: equation.0) }
            }
            return result
        }
        func renderNode(_ node: any Markup, _ attrs: [NSAttributedString.Key: Any], listDepth: Int = 0) -> NSMutableAttributedString {
            var attributes = attrs
            let result = NSMutableAttributedString()
            switch node {
            case let node as Markdown.Text: return text(node.string, attributes)
            case is SoftBreak, is LineBreak: return text("\n", attributes)
            case let node as InlineCode:
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: fontSize - 1, weight: .regular)
                attributes[.backgroundColor] = NSColor.adaptive(0xeaeaec, 0x34343a)
                return NSMutableAttributedString(string: restoreEquations(node.code, equations: equations, includeDelimiters: true), attributes: attributes)
            case let node as CodeBlock:
                attributes[.font] = NSFont.monospacedSystemFont(ofSize: fontSize - 1, weight: .regular)
                attributes[.backgroundColor] = NSColor.adaptive(0xeaeaec, 0x34343a)
                let code = node.code.replacingOccurrences(of: #"\n$"#, with: "", options: .regularExpression)
                return NSMutableAttributedString(string: restoreEquations(code, equations: equations, includeDelimiters: true) + "\n", attributes: attributes)
            case let node as Heading:
                attributes[.font] = NSFont.boldSystemFont(ofSize: fontSize + CGFloat(max(1, 5 - node.level)))
            case is Strong: attributes[.font] = NSFontManager.shared.convert(attrs[.font] as? NSFont ?? .systemFont(ofSize: fontSize), toHaveTrait: .boldFontMask)
            case is Emphasis: attributes[.font] = NSFontManager.shared.convert(attrs[.font] as? NSFont ?? .systemFont(ofSize: fontSize), toHaveTrait: .italicFontMask)
            case is Strikethrough: attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            case let node as Markdown.Link:
                if let destination = node.destination, let url = URL(string: destination), ["http", "https", "mailto"].contains(url.scheme ?? "") { attributes[.link] = url }
            case is BlockQuote:
                let p = paragraph.mutableCopy() as! NSMutableParagraphStyle
                p.headIndent = 12; p.firstLineHeadIndent = 12
                attributes[.paragraphStyle] = p
                attributes[.foregroundColor] = NSColor.secondaryLabelColor
            case is ThematicBreak:
                let image = NSImage(size: NSSize(width: max(20, width), height: 13), flipped: false) { rect in
                    NSColor.separatorColor.setFill(); NSRect(x: 0, y: 6, width: rect.width, height: 0.5).fill(); return true
                }
                let attachment = NSTextAttachment(); attachment.image = image
                result.append(NSAttributedString(attachment: attachment)); result.append(text("\n", attrs)); return result
            case let node as Markdown.Table:
                let table = NSTextTable(); table.numberOfColumns = node.maxColumnCount
                table.collapsesBorders = true; table.layoutAlgorithm = .automaticLayoutAlgorithm
                let rows: [any Markup] = [node.head] + Array(node.body.children)
                for (rowIndex, row) in rows.enumerated() {
                    for (column, cell) in row.children.enumerated() {
                        let block = NSTextTableBlock(table: table, startingRow: rowIndex, rowSpan: 1, startingColumn: column, columnSpan: 1)
                        block.setWidth(0.5, type: .absoluteValueType, for: .border)
                        block.setBorderColor(.separatorColor)
                        block.setWidth(5, type: .absoluteValueType, for: .padding)
                        let p = paragraph.mutableCopy() as! NSMutableParagraphStyle
                        p.textBlocks = [block]; p.paragraphSpacing = 0
                        var a = attrs; a[.paragraphStyle] = p
                        if rowIndex == 0 { a[.font] = NSFont.boldSystemFont(ofSize: fontSize) }
                        for child in cell.children { result.append(renderNode(child, a, listDepth: listDepth)) }
                        result.append(text("\n", a))
                    }
                }
                return result
            case let node as HTMLBlock: return text(node.rawHTML + "\n", attrs)
            case let node as InlineHTML: return text(node.rawHTML, attrs)
            case is ListItem:
                let index = node.indexInParent
                let start = (node.parent as? OrderedList)?.startIndex ?? 1
                let indent = String(repeating: "  ", count: max(0, listDepth - 1))
                let marker = indent + (node.parent is OrderedList ? "\(start + UInt(index)). " : "• ")
                result.append(text(marker, attrs))
            default: break
            }
            let nextDepth = node is OrderedList || node is UnorderedList ? listDepth + 1 : listDepth
            for child in node.children { result.append(renderNode(child, attributes, listDepth: nextDepth)) }
            if node is Paragraph || node is Heading || node is BlockQuote { result.append(text("\n", attrs)) }
            return result
        }
        let result = renderNode(Document(parsing: input), base)
        while result.length > 0, result.string.last?.isWhitespace == true { result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1)) }
        return result
    }

    static func plainText(_ source: String) -> String {
        guard !source.isEmpty else { return "" }
        let extracted = extractEquations(source)
        let equations = extracted.equations
        func renderPlain(_ node: any Markup, listDepth: Int = 0) -> String {
            switch node {
            case let node as Markdown.Text:
                return restoreEquations(node.string, equations: equations, includeDelimiters: false)
            case is SoftBreak, is LineBreak:
                return "\n"
            case let node as InlineCode:
                return restoreEquations(node.code, equations: equations, includeDelimiters: true)
            case let node as CodeBlock:
                let code = node.code.replacingOccurrences(of: #"\n$"#, with: "", options: .regularExpression)
                return restoreEquations(code, equations: equations, includeDelimiters: true) + "\n"
            case is ThematicBreak:
                return "\n"
            case let node as Markdown.Table:
                let rows: [any Markup] = [node.head] + Array(node.body.children)
                return rows.map { row in
                    row.children.map { cell in cell.children.map { renderPlain($0, listDepth: listDepth) }.joined().trimmed }.joined(separator: "\t")
                }.joined(separator: "\n") + "\n"
            case let node as HTMLBlock:
                return restoreEquations(node.rawHTML, equations: equations, includeDelimiters: false) + "\n"
            case let node as InlineHTML:
                return restoreEquations(node.rawHTML, equations: equations, includeDelimiters: false)
            case is ListItem:
                let index = node.indexInParent
                let start = (node.parent as? OrderedList)?.startIndex ?? 1
                let indent = String(repeating: "  ", count: max(0, listDepth - 1))
                let marker = indent + (node.parent is OrderedList ? "\(start + UInt(index)). " : "• ")
                return marker + node.children.map { renderPlain($0, listDepth: listDepth) }.joined()
            default:
                let nextDepth = node is OrderedList || node is UnorderedList ? listDepth + 1 : listDepth
                var content = node.children.map { renderPlain($0, listDepth: nextDepth) }.joined()
                if node is Paragraph || node is Heading || node is BlockQuote { content += "\n" }
                return content
            }
        }
        return renderPlain(Document(parsing: extracted.input)).trimmed
    }
}

final class RichTextView: NSTextView {
    private var renderedText = ""
    private var renderedFontSize: CGFloat = 0
    private var renderedAppearance: NSAppearance.Name?
    private var renderedWidth: CGFloat = 0
    func render(_ text: String, fontSize: CGFloat, width: CGFloat) {
        let appearance = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        guard text != renderedText || fontSize != renderedFontSize || abs(width - renderedWidth) > 0.5 || appearance != renderedAppearance else { return }
        let selection = selectedRanges
        effectiveAppearance.performAsCurrentDrawingAppearance {
            textStorage?.setAttributedString(NativeMarkdown.render(text, fontSize: fontSize, width: width))
        }
        renderedText = text; renderedFontSize = fontSize; renderedWidth = width; renderedAppearance = appearance
        let length = (string as NSString).length
        let validSelection = selection.filter { $0.rangeValue.location != NSNotFound && NSMaxRange($0.rangeValue) <= length }
        selectedRanges = validSelection.isEmpty ? [NSValue(range: NSRange(location: 0, length: 0))] : validSelection
    }
}

struct RichText: NSViewRepresentable {
    let text: String
    var fontSize: CGFloat = 14
    @Environment(\.colorScheme) var colorScheme
    func makeNSView(context: Context) -> RichTextView {
        let view = RichTextView()
        view.isEditable = false; view.isSelectable = true; view.drawsBackground = false
        view.textContainerInset = .zero; view.textContainer?.lineFragmentPadding = 0
        view.isVerticallyResizable = true; view.isHorizontallyResizable = false
        view.textContainer?.widthTracksTextView = true
        view.linkTextAttributes = [.foregroundColor: NSColor.labelColor, .underlineStyle: NSUnderlineStyle.single.rawValue]
        view.setAccessibilityIdentifier("translation-result")
        return view
    }
    func updateNSView(_ view: RichTextView, context: Context) {
        view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        view.render(text, fontSize: fontSize, width: max(100, view.bounds.width))
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RichTextView, context: Context) -> CGSize? {
        let width = max(100, proposal.width ?? 400)
        nsView.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        nsView.render(text, fontSize: fontSize, width: width)
        nsView.textContainer?.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        guard let manager = nsView.layoutManager, let container = nsView.textContainer else { return nil }
        manager.ensureLayout(for: container)
        return NSSize(width: width, height: max(20, ceil(manager.usedRect(for: container).height)))
    }
}
