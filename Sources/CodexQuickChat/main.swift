import SwiftUI
import AppKit

@main
struct CodexQuickChatApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Codex Quick Chat", systemImage: "sparkles") {
            QuickChatView()
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Keep the utility in the menu bar without adding a Dock icon.
        NSApp.setActivationPolicy(.accessory)
    }
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: Role
    let text: String

    enum Role { case user, assistant }
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var input = ""
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var isRunning = false
    @Published private(set) var progressMessage = ""
    @Published private(set) var isInterrupted = false
    @Published var errorMessage: String?
    private var lastPrompt = ""

    func send() {
        let prompt = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isRunning else { return }
        input = ""
        errorMessage = nil
        isInterrupted = false
        lastPrompt = prompt
        messages.append(ChatMessage(role: .user, text: prompt))
        isRunning = true
        progressMessage = "正在连接 Codex…"

        Task { [weak self] in
            guard let self else { return }
            do {
                try? await Task.sleep(for: .milliseconds(260))
                self.progressMessage = "正在搜索资料…"
                try? await Task.sleep(for: .milliseconds(420))
                self.progressMessage = "正在生成回答…"
                let answer = try await CodexRunner.run(prompt: prompt)
                self.progressMessage = "正在整理回答…"
                var streamed = ""
                let chunks = answer.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
                for (index, chunk) in chunks.enumerated() {
                    streamed += chunk
                    if index < chunks.count - 1 { streamed += " " }
                    if let last = self.messages.last, last.role == .assistant {
                        self.messages[self.messages.count - 1] = ChatMessage(role: .assistant, text: streamed)
                    } else {
                        self.messages.append(ChatMessage(role: .assistant, text: streamed))
                    }
                    try? await Task.sleep(for: .milliseconds(10))
                }
            } catch {
                if !self.isInterrupted { self.errorMessage = error.localizedDescription }
            }
            self.isRunning = false
            self.progressMessage = ""
        }
    }

    func interrupt() {
        guard isRunning else { return }
        isInterrupted = true
        progressMessage = "已暂停，可点击继续"
        CodexRunner.interrupt()
    }

    func resume() {
        guard !isRunning, !lastPrompt.isEmpty else { return }
        input = lastPrompt
        send()
    }

    func clear() {
        messages.removeAll()
        errorMessage = nil
        progressMessage = ""
        isInterrupted = false
        lastPrompt = ""
    }
}

struct QuickChatView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = ChatViewModel()
    @FocusState private var inputFocused: Bool
    @State private var isPresented = false

    var body: some View {
        ZStack {
            Color.gray.opacity(0.10).ignoresSafeArea()
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            Color.white.opacity(0.08).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                conversation
                composer
            }
        }
        .frame(width: 440, height: 580)
        .background(.thickMaterial)
        .scaleEffect(isPresented ? 1 : 0.97, anchor: .top)
        .opacity(isPresented ? 1 : 0)
        .animation(.easeOut(duration: 0.18), value: isPresented)
        .onAppear {
            inputFocused = true
            isPresented = true
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "terminal.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text("Codex 快速对话").font(.system(.headline, design: .rounded, weight: .semibold))
                HStack(spacing: 5) {
                    Circle().fill(.green).frame(width: 6, height: 6)
                    Text("临时会话 · gpt-6.2-sol · 中等推理").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            HeaderButton(systemName: "rectangle.portrait.and.arrow.right", help: "退出应用", action: {
                NSApplication.shared.terminate(nil)
            })
            HeaderButton(systemName: "trash", help: "清空会话", action: model.clear)
            HeaderButton(systemName: "xmark", help: "关闭", action: { dismiss() })
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if model.messages.isEmpty {
                        VStack(spacing: 12) {
                            ZStack {
                                Circle().fill(Color.blue.opacity(0.10)).frame(width: 64, height: 64)
                                Image(systemName: "text.bubble.fill").font(.system(size: 26, weight: .medium)).foregroundStyle(.blue)
                            }
                            Text("有什么可以帮你？").font(.system(.title3, design: .rounded, weight: .semibold))
                            Text("快速查资料、解释概念，或开始一段头脑风暴").font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 105)
                    }
                    ForEach(model.messages) { message in MessageBubble(message: message).id(message.id) }
                    if model.isRunning {
                        HStack(spacing: 9) {
                            ProgressView().controlSize(.small)
                            Text(model.progressMessage.isEmpty ? "正在思考…" : model.progressMessage).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                    }
                    if let error = model.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.red).padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 14)
            }
            .scrollIndicators(.hidden)
            .onChange(of: model.messages.count) { _, _ in
                if let id = model.messages.last?.id { withAnimation(.easeOut(duration: 0.22)) { proxy.scrollTo(id, anchor: .bottom) } }
            }
        }
    }

    private var composer: some View {
        let canSend = !model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 9) {
            TextField("输入问题…", text: $model.input, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...5)
                .focused($inputFocused)
                .onSubmit { model.send() }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.thinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.7) }
            if model.isRunning {
                Button(action: model.interrupt) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Color.orange)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 2)
                .help("中断")
            } else if model.isInterrupted {
                Button(action: model.resume) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Color.accentColor)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 2)
                .help("继续")
            } else {
                Button(action: model.send) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(canSend ? .white : .secondary)
                        .frame(width: 40, height: 40)
                        .background(canSend ? Color.accentColor : Color.primary.opacity(0.12))
                        .clipShape(Circle())
                        .animation(.easeOut(duration: 0.16), value: canSend)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .help("发送")
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 13)
        .background(.ultraThinMaterial)
    }
}

struct HeaderButton: View {
    let systemName: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName).font(.system(size: 12, weight: .semibold)).frame(width: 26, height: 26).background(.thinMaterial).clipShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }
}

struct MessageBubble: View {
    let message: ChatMessage

    private var renderedText: Text {
        let readableText = MessageBubble.normalizeMarkdown(message.text)
        if let markdown = try? AttributedString(markdown: readableText, options: .init(interpretedSyntax: .full)) {
            return Text(markdown)
        }
        return Text(readableText)
    }

    private static func normalizeMarkdown(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "\\\\n", with: "\n")
        result = addWordSpacing(to: result)

        // Models sometimes put a bold section title immediately after the previous sentence.
        // Give each bold span its own paragraph before Markdown parsing.
        if let regex = try? NSRegularExpression(pattern: "(?<![\\n])\\*\\*([^*\\n]+)\\*\\*") {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "\\n\\n**$1**")
        }

        // Repair common section labels when a model returns them on one line.
        for label in ["是什么", "主要特点", "需要注意的风险", "简单来说"] {
            result = result.replacingOccurrences(of: label, with: "\(label)\n\n")
        }
        if let sentenceRegex = try? NSRegularExpression(pattern: "([。！？])(?=[^\\n])") {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = sentenceRegex.stringByReplacingMatches(in: result, range: range, withTemplate: "$1\n\n")
        }
        result = result.replacingOccurrences(of: "\n\n\n", with: "\n\n")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func addWordSpacing(to text: String) -> String {
        var result = text
        for pattern in ["([\\p{Han}])([A-Za-z0-9])", "([A-Za-z0-9])([\\p{Han}])"] {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "$1 $2")
        }
        return result
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            if message.role == .assistant {
                Image(systemName: "terminal.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.blue).frame(width: 25, height: 25).background(Color.blue.opacity(0.10)).clipShape(Circle())
            }
            renderedText
                .font(.body)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(message.role == .user ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.055))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.primary.opacity(message.role == .user ? 0.05 : 0.035), lineWidth: 0.6) }
                .frame(maxWidth: 330, alignment: message.role == .user ? .trailing : .leading)
            if message.role == .user {
                Image(systemName: "person.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).frame(width: 25, height: 25).background(Color.primary.opacity(0.07)).clipShape(Circle())
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
        .padding(.horizontal, 16)
    }
}

enum CodexRunner {
    @MainActor private static var activeProcess: Process?

    enum RunnerError: LocalizedError {
        case unavailable
        case failed(String)
        case noAnswer

        var errorDescription: String? {
            switch self {
            case .unavailable: return "找不到 codex 命令，请确认 Codex CLI 已安装。"
            case .failed(let message): return message
            case .noAnswer: return "Codex 没有返回可显示的回答。"
            }
        }
    }

    @MainActor
    static func run(prompt: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let output = Pipe()
            let error = Pipe()
            guard let codexPath = findCodexPath() else {
                continuation.resume(throwing: RunnerError.unavailable)
                return
            }
            process.executableURL = URL(fileURLWithPath: codexPath)
            let formattedPrompt = "请使用清晰的 Markdown 格式回答。内容较长时分成多个自然段，必要时使用小标题和列表。中文与英文或数字之间保留空格。不要把整段内容写成一大段。\n\n用户问题：\(prompt)"
            process.arguments = [
                "--search", "exec", "--ephemeral", "--skip-git-repo-check", "--sandbox", "read-only",
                "-m", "gpt-6.2-sol", "-c", "model_reasoning_effort=\"medium\"",
                "--json", "-C", "/tmp", formattedPrompt
            ]
            process.standardOutput = output
            process.standardError = error
            do {
                try process.run()
                activeProcess = process
            } catch {
                continuation.resume(throwing: error)
                return
            }
            process.terminationHandler = { process in
                Task { @MainActor in
                    if activeProcess === process { activeProcess = nil }
                }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                let stderr = error.fileHandleForReading.readDataToEndOfFile()
                guard process.terminationStatus == 0 else {
                    let message = String(data: stderr, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: RunnerError.failed(message?.isEmpty == false ? message! : "Codex 执行失败（退出码 \(process.terminationStatus)）。"))
                    return
                }
                guard let answer = parseFinalAnswer(data) else {
                    continuation.resume(throwing: RunnerError.noAnswer)
                    return
                }
                continuation.resume(returning: answer)
            }
        }
    }

    @MainActor
    static func interrupt() {
        activeProcess?.terminate()
        activeProcess = nil
    }

    nonisolated private static func findCodexPath() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if let customPath = ProcessInfo.processInfo.environment["CODEX_CLI_PATH"],
           FileManager.default.isExecutableFile(atPath: customPath) {
            return customPath
        }
        let candidates = [
            "\(home)/.local/bin/codex",
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex",
            "/usr/bin/codex"
        ]
        return candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) })
    }

    nonisolated private static func parseFinalAnswer(_ data: Data) -> String? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        var latest: String?
        for line in text.split(separator: "\n") {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if json["type"] as? String == "item.completed",
               let item = json["item"] as? [String: Any],
               item["type"] as? String == "agent_message",
               let message = item["text"] as? String {
                latest = message
            }
        }
        if let latest { return latest }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }
}
