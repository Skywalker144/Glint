import SwiftUI
import AppKit
import ApplicationServices
import ServiceManagement
import GlintCore

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, translate, ai, hotkeys, permissions, history, about

    var id: Self { self }
    var title: String {
        switch self {
        case .general: "通用"
        case .translate: "翻译"
        case .ai: "提示词"
        case .hotkeys: "快捷键"
        case .permissions: "权限"
        case .history: "历史"
        case .about: "关于"
        }
    }
    var symbol: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .translate: "globe"
        case .ai: "sparkles"
        case .hotkeys: "keyboard"
        case .permissions: "lock.shield"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }
    var detail: String {
        switch self {
        case .general: "配置启动项、划词浮标与网络代理。"
        case .translate: "选择翻译引擎、配置模型与默认语言方向。"
        case .ai: "定制 AI 翻译与双语单词词典的输出风格。"
        case .hotkeys: "点击录制组合键，按 Esc 取消，按 Delete 清空。"
        case .permissions: "管理截图与跨应用划词所需的系统权限。"
        case .history: "搜索、回看和管理最近 100 条翻译记录。"
        case .about: "版本信息、应用内更新与更新日志。"
        }
    }
}

struct SettingsView: View {
    static let size = CGSize(width: 800, height: 650)
    @Bindable var model: AppModel
    @ViewState<SettingsPage> var tab = .general
    @ViewState<String> private var historySearch = ""
    @ViewState<Bool> private var clearConfirmation = false
    @ViewState<String> private var networkStatus = ""
    @ViewState<Bool> private var networkFailed = false
    @ViewState<String> private var engineStatus = ""
    @ViewState<Bool> private var engineFailed = false
    @ViewState<[String]> private var models: [String] = []
    @ViewState<Bool> private var busy = false
    @ViewState<Bool> private var accessibility = AXIsProcessTrusted()
    @ViewState<Bool> private var screen = CGPreflightScreenCaptureAccess()
    @ViewState<SMAppService.Status> private var loginStatus = SMAppService.mainApp.status
    private let popupPositions = [(id: "bottom-right", title: "右下"), (id: "bottom-left", title: "左下"), (id: "top-right", title: "右上"), (id: "top-left", title: "左上")]
    private var provider: Provider { Provider.find(model.settings.engine) ?? Catalog.providers[0] }
    private var config: ProviderConfig { model.settings.providers[provider.id] ?? .init() }
    private var filteredHistory: [HistoryItem] { model.history.filter { historySearch.isEmpty || ($0.original + $0.translated).localizedCaseInsensitiveContains(historySearch) } }
    private var pollPermissions: Bool { model.settingsVisible && tab == .permissions }
    private var saveIsError: Bool { !model.saveMessage.isEmpty && model.saveMessage != "已自动保存" }

    var body: some View {
        WindowCard(radius: Design.windowRadius, background: SettingsPalette.background) {
            HStack(spacing: 0) {
                sidebar
                Rectangle().fill(Design.separator).frame(width: 1)
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(tab.title).font(.system(size: 22, weight: .semibold))
                            Text(tab.detail).font(.system(size: 12)).foregroundStyle(SettingsPalette.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        IconButton(symbol: "xmark", label: "关闭设置", action: model.closeSettings)
                    }.padding(.horizontal, 26).padding(.top, 24).padding(.bottom, 18).background(WindowDragArea())
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            switch tab {
                            case .general: general
                            case .translate: translation
                            case .ai: prompts
                            case .hotkeys: hotkeys
                            case .permissions: permissions
                            case .history: history
                            case .about: about
                            }
                        }.padding(.horizontal, 26).padding(.top, 2).padding(.bottom, 26).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).id(tab)
                    HStack(spacing: 7) {
                        Circle()
                            .fill(saveIsError ? Color.orange : Color.green.opacity(0.85))
                            .frame(width: 6, height: 6)
                        Text(model.saveMessage.isEmpty ? "更改自动保存" : model.saveMessage)
                            .foregroundStyle(saveIsError ? Color.orange : SettingsPalette.secondary)
                            .textSelection(.enabled)
                        Spacer(minLength: 0)
                    }.font(.system(size: 11)).padding(.horizontal, 26).padding(.vertical, 10)
                        .background(SettingsPalette.background)
                        .overlay(alignment: .top) { Rectangle().fill(Design.separator).frame(height: 1) }
                }.background(SettingsPalette.background)
            }.frame(minHeight: 360)
                .buttonStyle(SettingsButtonStyle()).textFieldStyle(SettingsTextFieldStyle())
        }.onExitCommand(perform: model.closeSettings)
            .task(id: pollPermissions) {
                refreshSystemStatus()
                guard pollPermissions else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2))
                    refreshSystemStatus()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                if model.settingsVisible { refreshSystemStatus() }
            }
            .alert("确定要清空所有翻译历史吗？", isPresented: $clearConfirmation) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive, action: model.clearHistory)
            }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                AppIcon(size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Glint").font(.system(size: 14, weight: .semibold))
                    Text("偏好设置").font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 8).padding(.top, 12)
            VStack(spacing: 3) {
                ForEach(SettingsPage.allCases) { page in
                    let selected = tab == page
                    Button { tab = page } label: {
                        HStack(spacing: 9) {
                            Image(systemName: page.symbol).font(.system(size: 13, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? Design.accent : SettingsPalette.secondary)
                                .frame(width: 18)
                            Text(page.title)
                            Spacer(minLength: 0)
                        }
                    }.buttonStyle(SettingsNavigationStyle(selected: selected))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Spacer(minLength: 0)
            Text("Glint v\(AppVersion.current)").font(.system(size: 10.5)).monospacedDigit()
                .foregroundStyle(SettingsPalette.secondary)
                .padding(.horizontal, 10).padding(.bottom, 6)
        }.padding(12).frame(width: 188).background(WindowDragArea()).background(SettingsPalette.sidebar)
    }

    func section(_ title: String, _ detail: String = "") -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 13.5, weight: .semibold))
            if !detail.isEmpty {
                Text(detail).font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.horizontal, 4)
    }

    var general: some View {
        Group {
            VStack(alignment: .leading, spacing: 10) {
                section("启动与窗口")
                SettingsCard {
                    GlintToggle(title: "开机时自动启动", detail: "登录后在菜单栏静默待命", symbol: "power", isOn: model.binding(\.launchAtLogin))
                    if model.settings.launchAtLogin && loginStatus == .requiresApproval {
                        HStack(spacing: 8) {
                            Text("请在系统设置的「登录项」中允许 Glint 自动启动。").font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                            Spacer(minLength: 0)
                            Button("打开登录项设置") { SMAppService.openSystemSettingsLoginItems() }
                        }
                    }
                    SettingsDivider()
                    GlintToggle(title: "钉住主窗口", detail: "切换应用时保持翻译浮窗显示", symbol: "pin", isOn: model.binding(\.pinned))
                    SettingsDivider()
                    GlintToggle(title: "隐藏菜单栏图标", detail: "隐藏后仍可用快捷键呼出翻译窗并进入设置", symbol: "menubar.rectangle", isOn: model.binding(\.hideTrayIcon))
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                section("划词翻译", "选中文字后在光标附近显示「译」，点击即可翻译；需要辅助功能权限。")
                SettingsCard {
                    GlintToggle(title: "自动显示划词翻译图标", symbol: "cursorarrow.click.2", isOn: model.binding(\.selectionPopup))
                    SettingsDivider()
                    Group {
                        SettingsRow(title: "显示方位", detail: "靠近屏幕边缘时自动避让") {
                            ChoiceMenu(title: "显示方位", value: popupPositions.first { $0.id == model.settings.selectionPopupOptions.position }?.title ?? popupPositions[0].title, selection: model.binding(\.selectionPopupOptions.position)) {
                                ForEach(popupPositions, id: \.id) { Text($0.title).tag($0.id) }
                            }.frame(width: 148)
                        }
                        SettingsDivider()
                        SettingsRow(title: "显示距离", detail: "范围 0–100 像素") {
                            HStack(spacing: 6) {
                                TextField("距离", value: model.binding(\.selectionPopupOptions.distance), format: .number).monospacedDigit().frame(width: 72).accessibilityLabel("显示距离")
                                Stepper("", value: model.binding(\.selectionPopupOptions.distance), in: 0...100, step: 2).labelsHidden()
                                Text("px").font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary).frame(width: 22, alignment: .leading).opacity(model.settings.selectionPopup ? 1 : 0.45)
                            }
                        }
                        SettingsDivider()
                        SettingsRow(title: "出现延迟", detail: "范围 0–2000 毫秒") {
                            HStack(spacing: 6) {
                                TextField("延迟", value: model.binding(\.selectionPopupOptions.delayMs), format: .number).monospacedDigit().frame(width: 72).accessibilityLabel("出现延迟")
                                Stepper("", value: model.binding(\.selectionPopupOptions.delayMs), in: 0...2000, step: 20).labelsHidden()
                                Text("ms").font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary).frame(width: 22, alignment: .leading).opacity(model.settings.selectionPopup ? 1 : 0.45)
                            }
                        }
                    }.disabled(!model.settings.selectionPopup)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                section("网络代理", "翻译、在线朗读与检查更新统一复用此网络配置。")
                SettingsCard {
                    GlintToggle(title: "使用代理", detail: "关闭时所有请求直连", symbol: "network", isOn: model.binding(\.proxy.enabled))
                    SettingsDivider()
                    HStack(spacing: 10) {
                        Text("代理地址").font(.system(size: 13, weight: .medium)).frame(width: 66, alignment: .leading)
                        TextField("127.0.0.1:7890", text: model.binding(\.proxy.url, debounced: true)).accessibilityLabel("代理地址")
                        Button("测试连接", action: testProxy).disabled(busy)
                    }
                    if !networkStatus.isEmpty {
                        StatusPill(text: networkStatus, symbol: networkFailed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill", tint: networkFailed ? .orange : .green)
                    }
                }
            }
        }
    }

    func providerBinding(_ keyPath: WritableKeyPath<ProviderConfig, String>, debounced: Bool = true) -> Binding<String> {
        Binding(get: { config[keyPath: keyPath] }, set: { value in
            let currentID = provider.id
            if debounced { model.changeSettingsDebounced { $0.providers[currentID, default: .init()][keyPath: keyPath] = value } }
            else { model.changeSettings { $0.providers[currentID, default: .init()][keyPath: keyPath] = value } }
        })
    }

    var translation: some View {
        Group {
            VStack(alignment: .leading, spacing: 10) {
                section("翻译引擎")
                SettingsCard {
                    SettingsRow(title: "翻译服务商", detail: provider.desc ?? "") {
                        ChoiceMenu(title: "翻译服务商", value: provider.label, selection: model.binding(\.engine)) {
                            ForEach(Catalog.providers) { Text($0.label).tag($0.id) }
                        }.frame(width: 224)
                    }
                    if provider.isAI {
                        SettingsDivider()
                        if provider.id == "custom" {
                            HStack(spacing: 10) {
                                Text("Base URL").font(.system(size: 13, weight: .medium)).frame(width: 68, alignment: .leading)
                                TextField("https://... 或 http://127.0.0.1:11434/v1", text: providerBinding(\.baseURL)).accessibilityLabel("Base URL")
                            }
                        }
                        HStack(spacing: 10) {
                            HStack(spacing: 4) {
                                Text("API Key").font(.system(size: 13, weight: .medium))
                            }.frame(width: 68, alignment: .leading)
                            SecretField(placeholder: provider.id == "custom" ? "本地服务可留空" : (provider.keyHint ?? "sk-..."), text: providerBinding(\.apiKey))
                            if let link = provider.keyURL, let url = URL(string: link) {
                                Link("获取 ↗", destination: url).buttonStyle(.plain).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Design.accent)
                            }
                        }
                        HStack(spacing: 10) {
                            Text("模型").font(.system(size: 13, weight: .medium)).frame(width: 68, alignment: .leading)
                            ModelPicker(value: providerBinding(\.model), items: models.isEmpty ? provider.models ?? [] : models)
                            Button("加载模型", action: loadModels).disabled(busy)
                        }
                        SettingsDivider()
                        HStack(spacing: 10) {
                            Button("测试翻译", action: testEngine).disabled(busy)
                            if !engineStatus.isEmpty {
                                StatusPill(text: engineStatus, symbol: engineFailed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill", tint: engineFailed ? .orange : .green)
                            }
                            Spacer(minLength: 0)
                        }
                    } else {
                        SettingsDivider()
                        Text("免费 Google 翻译开箱即用，无需 API Key 或模型，也不使用系统提示词与单词词典。")
                            .font(.system(size: 12)).foregroundStyle(SettingsPalette.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                section("语言方向", "输入为主语言时译到副语言；其余语种自动译到主语言。")
                SettingsCard {
                    SettingsRow(title: "主语言") {
                        ChoiceMenu(title: "主语言", value: Language.label(model.settings.primaryLanguage), selection: Binding(get: { model.settings.primaryLanguage }, set: { next in
                            model.changeSettings {
                                if next == $0.secondaryLanguage { $0.secondaryLanguage = $0.primaryLanguage }
                                $0.primaryLanguage = next
                            }
                        })) { ForEach(Catalog.languages) { Text($0.label).tag($0.code) } }.frame(width: 224)
                    }
                    SettingsDivider()
                    SettingsRow(title: "副语言") {
                        ChoiceMenu(title: "副语言", value: Language.label(model.settings.secondaryLanguage), selection: Binding(get: { model.settings.secondaryLanguage }, set: { next in
                            model.changeSettings {
                                if next == $0.primaryLanguage { $0.primaryLanguage = $0.secondaryLanguage }
                                $0.secondaryLanguage = next
                            }
                        })) { ForEach(Catalog.languages) { Text($0.label).tag($0.code) } }.frame(width: 224)
                    }
                    let previewShape = RoundedRectangle(cornerRadius: Design.concentricRadius(outer: Design.cardRadius, inset: Design.cardPadding), style: .continuous)
                    VStack(spacing: 8) {
                        HStack {
                            Text(Language.label(model.settings.primaryLanguage) + "输入")
                            Spacer()
                            Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Design.accent)
                            Text(Language.label(model.settings.secondaryLanguage)).fontWeight(.medium).foregroundStyle(.primary)
                        }
                        HStack {
                            Text("其它语言输入")
                            Spacer()
                            Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Design.accent)
                            Text(Language.label(model.settings.primaryLanguage)).fontWeight(.medium).foregroundStyle(.primary)
                        }
                    }.font(.system(size: 11.5)).foregroundStyle(SettingsPalette.secondary)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(Design.subtle, in: previewShape)
                }
            }
        }.onChange(of: model.settings.engine) { _, _ in models = []; engineStatus = ""; engineFailed = false }
    }

    var prompts: some View {
        Group {
            if !provider.isAI {
                SettingsCard {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").font(.system(size: 18)).foregroundStyle(Design.accent)
                            .frame(width: 34, height: 34).background(Design.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("当前使用的是免费 Google 翻译").font(.system(size: 13, weight: .semibold))
                            Text("切换到任意 AI 服务商后，可自定义系统提示词并启用双语词典。").font(.system(size: 11.5)).foregroundStyle(SettingsPalette.secondary)
                        }
                        Spacer(minLength: 0)
                        Button("前往配置") { tab = .translate }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        section("系统提示词", "可用占位符：{{primary}}、{{secondary}}、{{target}}。")
                        Spacer()
                        Button("恢复默认") { model.changeSettings { $0.systemPrompt = Catalog.defaultSystemPrompt } }
                    }
                    PromptEditor(title: "系统提示词", text: model.binding(\.systemPrompt, debounced: true))
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        section("单词词典", "输入或划词选中单个词时，生成音标与紧凑释义。")
                        Spacer()
                        Button("恢复默认") { model.changeSettings { $0.dictionaryPrompt = Catalog.defaultDictionaryPrompt } }.disabled(!model.settings.dictionaryMode)
                    }
                    SettingsCard {
                        GlintToggle(title: "启用单词词典", detail: "输入单词、或划词选中单词时自动切换", symbol: "character.book.closed", isOn: model.binding(\.dictionaryMode))
                        SettingsDivider()
                        Group {
                            GlintToggle(title: "例句", detail: "一条自然短例句，附译文", isOn: model.binding(\.dictionaryExtras.examples))
                            SettingsDivider()
                            GlintToggle(title: "近义词 / 反义词", detail: "各最多三个，标明词性", isOn: model.binding(\.dictionaryExtras.synonyms))
                            SettingsDivider()
                            GlintToggle(title: "关联词", detail: "最多三个常用关联词，附简短释义", isOn: model.binding(\.dictionaryExtras.related))
                        }.disabled(!model.settings.dictionaryMode)
                    }
                    PromptEditor(title: "词典提示词", text: model.binding(\.dictionaryPrompt, debounced: true)).disabled(!model.settings.dictionaryMode)
                }
            }
        }
    }

    var hotkeys: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                section("全局快捷键")
                Spacer()
                Button("恢复默认") { model.changeSettings { $0.hotkeys = AppSettings().hotkeys } }
            }
            SettingsCard {
                ForEach([("input", "输入翻译", "打开翻译浮窗并直接输入"), ("screenshot", "截图翻译", "跨屏框选区域并离线 OCR 识别"), ("selection", "划词翻译", "直接翻译当前前台应用的选中文本"), ("clipboard", "剪贴板翻译", "立即翻译剪贴板中的文本")], id: \.0) { key, label, detail in
                    SettingsRow(title: label, detail: detail) {
                        HotkeyRecorder(value: Binding(get: { model.settings.hotkeys[key] ?? "" }, set: { value in model.changeSettings { $0.hotkeys[key] = value } }), onRecordingChanged: model.onRecordingHotkey).frame(width: 224, height: 30)
                    }
                    if key != "clipboard" { SettingsDivider() }
                }
            }
        }
    }

    var permissions: some View {
        VStack(alignment: .leading, spacing: 10) {
            section("系统授权")
            SettingsCard {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("辅助功能").font(.system(size: 13, weight: .semibold))
                        Text("用于跨应用划词取词与显示「译」浮标。").font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                    }
                    Spacer()
                    PermissionBadge(granted: accessibility)
                    Button("打开设置") {
                        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                        _ = AXIsProcessTrustedWithOptions(options)
                        Self.openPermission("Accessibility")
                    }
                }
                SettingsDivider()
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("屏幕录制").font(.system(size: 13, weight: .semibold))
                        Text("用于截图翻译时捕获屏幕内容。").font(.system(size: 11)).foregroundStyle(SettingsPalette.secondary)
                    }
                    Spacer()
                    PermissionBadge(granted: screen)
                    Button("打开设置") {
                        _ = CGRequestScreenCaptureAccess()
                        Self.openPermission("ScreenCapture")
                    }
                }
            }
            HStack(spacing: 10) {
                StatusPill(
                    text: "划词监听：" + (model.settings.selectionPopup ? (accessibility ? "已启用" : "等待辅助功能授权") : "已关闭"),
                    symbol: model.settings.selectionPopup && accessibility ? "checkmark.circle.fill" : "info.circle",
                    tint: model.settings.selectionPopup && accessibility ? .green : SettingsPalette.secondary
                )
                Spacer(minLength: 0)
                Button("刷新状态") { refreshSystemStatus() }
            }.padding(.horizontal, 4)
            Text("授权后如功能仍未生效，请退出并重新打开 Glint。").font(.system(size: 11.5)).foregroundStyle(SettingsPalette.secondary).padding(.horizontal, 4)
        }
    }

    var history: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                TextField("搜索原文或译文", text: $historySearch)
                StatusPill(text: historySearch.isEmpty ? "\(model.history.count) 条" : "\(filteredHistory.count) / \(model.history.count)", tint: SettingsPalette.secondary)
                Button("清空", role: .destructive) { clearConfirmation = true }.disabled(model.history.isEmpty)
            }
            if filteredHistory.isEmpty {
                SettingsCard {
                    VStack(spacing: 10) {
                        Image(systemName: historySearch.isEmpty ? "clock.arrow.circlepath" : "magnifyingglass").font(.system(size: 24, weight: .light))
                        Text(historySearch.isEmpty ? "暂无翻译历史" : "没有匹配的记录").font(.system(size: 12.5))
                    }.foregroundStyle(SettingsPalette.secondary).frame(maxWidth: .infinity).padding(.vertical, 48)
                }
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(filteredHistory) { item in
                        HistoryCard(item: item, retranslate: { model.openTranslation(item.original) }, remove: { model.removeHistory(item.id) })
                    }
                }
            }
        }
    }

    var about: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard {
                HStack(spacing: 14) {
                    AppIcon(size: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("闪译 · Glint").font(.system(size: 17, weight: .semibold))
                            StatusPill(text: "v" + AppVersion.current, tint: Design.accent)
                        }
                        Text("轻量原生 macOS 划词 / 截图 / 输入翻译工具").font(.system(size: 12)).foregroundStyle(SettingsPalette.secondary)
                    }
                    Spacer(minLength: 0)
                }
                SettingsDivider()
                HStack(spacing: 10) {
                    Button("检查更新") { Task { await model.update?.check() } }.disabled(model.update?.checking == true || model.update?.downloading == true)
                    if model.update?.ready == true { Button("重启以更新") { model.update?.apply() } }
                    Button("GitHub 仓库 ↗") { if let url = URL(string: AppVersion.repository) { NSWorkspace.shared.open(url) } }
                    if let update = model.update, !update.latest.isEmpty, let url = URL(string: update.releaseURL) {
                        Button("下载页面 ↗") { NSWorkspace.shared.open(url) }
                    }
                    Spacer(minLength: 0)
                }
                if let update = model.update, update.downloading {
                    ProgressView(value: update.progress).progressViewStyle(.linear).tint(Design.accent)
                }
                if let update = model.update, !update.message.isEmpty {
                    Text(update.message).font(.system(size: 11.5)).foregroundStyle(SettingsPalette.secondary).textSelection(.enabled)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                section("更新日志")
                SettingsCard {
                    ForEach(Array(Catalog.changelog.enumerated()), id: \.element.id) { index, entry in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text("v" + entry.version).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                                if entry.version == AppVersion.current { StatusPill(text: "当前", tint: Design.accent) }
                                Spacer(minLength: 0)
                                if let date = entry.date { Text(date).font(.system(size: 11)).monospacedDigit().foregroundStyle(SettingsPalette.secondary) }
                            }
                            ForEach(entry.items, id: \.self) {
                                Text("• " + $0).font(.system(size: 12)).foregroundStyle(SettingsPalette.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if index + 1 < Catalog.changelog.count { SettingsDivider() }
                    }
                }
            }
        }
    }

    private func refreshSystemStatus() {
        accessibility = AXIsProcessTrusted()
        screen = CGPreflightScreenCaptureAccess()
        loginStatus = SMAppService.mainApp.status
    }
    static func openPermission(_ kind: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + kind)!) }
    func testProxy() {
        model.flushPendingSettingsSave()
        busy = true; networkFailed = false; networkStatus = "测试中…"
        Task {
            defer { busy = false }
            do {
                let proxy = model.settings.proxy
                let client = try HTTPClient(proxy: proxy)
                var request = URLRequest(url: URL(string: "https://www.gstatic.com/generate_204")!); request.timeoutInterval = 8
                let start = Date(); _ = try await client.data(for: request)
                networkFailed = false
                networkStatus = (proxy.enabled ? "代理" : "直连") + "连接成功 · \(Int(Date().timeIntervalSince(start) * 1000)) ms"
            } catch { networkFailed = true; networkStatus = error.localizedDescription }
        }
    }
    func loadModels() {
        model.flushPendingSettingsSave()
        busy = true; engineFailed = false; engineStatus = "正在加载模型…"
        let selected = provider, saved = config
        Task {
            defer { busy = false }
            do {
                let engine = try TranslationEngine(client: HTTPClient(proxy: model.settings.proxy))
                let values = try await engine.models(provider: selected, config: saved)
                if provider.id == selected.id { models = values; engineFailed = false; engineStatus = "已加载 \(values.count) 个模型" }
            } catch {
                if provider.id == selected.id { engineFailed = true; engineStatus = HTTPClient.friendly(error, engine: selected.id) }
            }
        }
    }
    func testEngine() {
        model.flushPendingSettingsSave()
        busy = true; engineFailed = false; engineStatus = "测试翻译中…"
        let settings = model.settings, selectedID = provider.id
        Task {
            defer { busy = false }
            do {
                let request = try TranslationRequest.resolve("Hello, world. This is a test.", settings: settings, overrides: .init(mode: .translate))
                let engine = try TranslationEngine(client: HTTPClient(proxy: settings.proxy))
                let result = try await engine.translate("Hello, world. This is a test.", request: request) { _ in }
                if provider.id == selectedID { engineFailed = false; engineStatus = result.translated }
            } catch {
                if provider.id == selectedID { engineFailed = true; engineStatus = HTTPClient.friendly(error, engine: settings.engine) }
            }
        }
    }
}
