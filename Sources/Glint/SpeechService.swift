import AVFoundation
import Observation
import SwiftUI
import GlintCore

@MainActor @Observable
final class SpeechService: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    var channel = ""
    private(set) var loading = false
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var revision = UUID()
    @ObservationIgnored private var utterance: AVSpeechUtterance?
    @ObservationIgnored private var queue: [Data?] = []
    @ObservationIgnored private var currentIndex = 0
    @ObservationIgnored private var waitingForNext = false
    @ObservationIgnored private var fetchDone = false
    override init() { super.init(); synthesizer.delegate = self }
    func stop() {
        revision = UUID(); task?.cancel(); task = nil; player?.stop(); player = nil
        utterance = nil; synthesizer.stopSpeaking(at: .immediate)
        queue.removeAll(); currentIndex = 0; waitingForNext = false; fetchDone = false
        channel = ""; loading = false
    }
    func speak(_ text: String, language: String, proxy: ProxySettings, channel: String) {
        if self.channel == channel { stop(); return }
        stop()
        let cleaned = text.trimmed
        guard !cleaned.isEmpty else { return }
        let token = UUID(); revision = token; self.channel = channel; loading = true
        let code = Language.valid(language) ? language : (Language.detect(cleaned) ?? Language.guess(cleaned))
        let parts = Self.split(cleaned)
        queue = Array(repeating: nil, count: parts.count)
        currentIndex = 0; waitingForNext = false; fetchDone = false
        task = Task {
            do {
                let client = try HTTPClient(proxy: proxy)
                func fetch(_ index: Int) async throws -> Data {
                    var url = URLComponents(string: "https://translate.googleapis.com/translate_tts")!
                    url.queryItems = ["ie": "UTF-8", "client": "tw-ob", "tl": code, "total": String(parts.count), "idx": String(index), "textlen": String(parts[index].utf16.count), "q": parts[index]].map { URLQueryItem(name: $0.key, value: $0.value) }
                    var request = URLRequest(url: url.url!); request.timeoutInterval = 4
                    request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
                    request.setValue("https://translate.google.com/", forHTTPHeaderField: "Referer")
                    return try await client.data(for: request)
                }
                let first = try await fetch(0)
                try Task.checkCancellation()
                guard revision == token else { return }
                queue[0] = first
                try startChunk(0, token: token)
                for index in 1..<parts.count {
                    try Task.checkCancellation()
                    guard revision == token else { return }
                    guard let data = try? await fetch(index), revision == token else { break }
                    queue[index] = data
                    if waitingForNext && currentIndex == index {
                        waitingForNext = false
                        if (try? startChunk(index, token: token)) == nil { stop(); return }
                    }
                }
                guard revision == token else { return }
                fetchDone = true
                if waitingForNext { stop() }
            } catch {
                guard revision == token, !Task.isCancelled else { return }
                fallbackSpeak(cleaned, code: code)
            }
        }
    }
    private func startChunk(_ index: Int, token: UUID) throws {
        guard revision == token, queue.indices.contains(index), let data = queue[index] else { return }
        let nextPlayer = try AVAudioPlayer(data: data)
        nextPlayer.delegate = self
        guard nextPlayer.play() else { throw GlintError.message("无法播放朗读音频") }
        player = nextPlayer; currentIndex = index; loading = false
    }
    private func fallbackSpeak(_ text: String, code: String) {
        let utterance = AVSpeechUtterance(string: text)
        self.utterance = utterance; loading = false
        utterance.voice = AVSpeechSynthesisVoice(language: code)
        synthesizer.speak(utterance)
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.player === player else { return }
            let next = self.currentIndex + 1
            guard next < self.queue.count else { self.stop(); return }
            self.currentIndex = next
            if self.queue[next] != nil {
                if (try? self.startChunk(next, token: self.revision)) == nil { self.stop() }
            } else if self.fetchDone {
                self.stop()
            } else {
                self.waitingForNext = true; self.loading = true
            }
        }
    }
    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in if self.player === player { self.stop() } }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.utterance === utterance { self.channel = ""; self.utterance = nil } }
    }
    static func split(_ text: String) -> [String] {
        var remaining = Array(text.trimmed), result: [String] = []
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。．.!?！？,，、;；:："))
        while remaining.count > 190 && result.count < 4 {
            let index = stride(from: 189, through: 96, by: -1).first { remaining[$0].unicodeScalars.allSatisfy { separators.contains($0) } } ?? 189
            result.append(String(remaining.prefix(index + 1)).trimmed); remaining.removeFirst(index + 1)
        }
        if !remaining.isEmpty { result.append(String(remaining.prefix(190)).trimmed) }
        return result.filter { !$0.isEmpty }
    }
}

struct SpeechButton: View {
    let speech: SpeechService
    let channel: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Group {
                if speech.channel == channel && speech.loading { ProgressView().controlSize(.mini) }
                else { Image(systemName: speech.channel == channel ? "stop.fill" : "speaker.wave.2").font(.system(size: 13)) }
            }.frame(width: 24, height: 24)
        }.buttonStyle(GlintButtonStyle(selected: speech.channel == channel, horizontalPadding: 0, verticalPadding: 0))
            .help(speech.channel == channel ? "停止朗读" : label).accessibilityLabel(speech.channel == channel ? "停止朗读" : label)
    }
}
