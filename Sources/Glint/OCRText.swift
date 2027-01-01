import Foundation
import GlintCore

struct OCRLine {
    let text: String
    let bounds: CGRect
}

enum OCRText {
    static func paragraphs(_ lines: [OCRLine]) -> String {
        let byVertical = lines.filter { !$0.text.trimmed.isEmpty }.sorted {
            $0.bounds.midY != $1.bounds.midY ? $0.bounds.midY > $1.bounds.midY : $0.bounds.minX < $1.bounds.minX
        }
        var rows: [[OCRLine]] = []
        for line in byVertical {
            if let lastRow = rows.last, let anchor = lastRow.first,
               abs(anchor.bounds.midY - line.bounds.midY) <= min(anchor.bounds.height, line.bounds.height) * 0.5 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        let sorted = rows.flatMap { $0.sorted { $0.bounds.minX < $1.bounds.minX } }
        var result = ""
        for (index, line) in sorted.enumerated() {
            let text = line.text.trimmed
            guard index > 0 else { result = text; continue }
            let previous = sorted[index - 1]
            let height = max(previous.bounds.height, line.bounds.height)
            let gap = previous.bounds.minY - line.bounds.maxY
            let deltaX = previous.bounds.minX - line.bounds.minX
            let aligned = abs(deltaX) < height * 0.8 || (deltaX > 0 && deltaX <= height * 2.5)
            let sameColumn = line.bounds.maxX > previous.bounds.minX && line.bounds.minX < previous.bounds.maxX
            let list = text.match(#"^(?:[•●▪–—-]|\d+[.)、])\s+"#) != nil
            let shortEnding = previous.bounds.width < line.bounds.width * 0.7 && previous.text.match(#"[。！？.!?:：]$"#) != nil
            if !sameColumn || !aligned || gap > height * 0.8 || gap < -height * 0.5 || list || shortEnding || abs(previous.bounds.height - line.bounds.height) > height * 0.3 {
                result += "\n\n" + text
            } else if result.hasSuffix("-"), text.match("^[a-z]") != nil {
                result.removeLast(); result += text
            } else {
                let cjk = #"[\p{script=Han}\p{script=Hiragana}\p{script=Katakana}，。！？、：；「」『』]"#
                let separator = String(result.suffix(1)).match(cjk) != nil || String(text.prefix(1)).match(cjk) != nil ? "" : " "
                result += separator + text
            }
        }
        return result
    }
}
