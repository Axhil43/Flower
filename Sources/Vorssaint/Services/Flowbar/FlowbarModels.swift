// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI

enum FlowbarDockEdge: String, CaseIterable, Identifiable, Codable {
    case left
    case right
    case both

    var id: String { rawValue }

    var label: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .both: return "Both"
        }
    }

    var symbol: String {
        switch self {
        case .left: return "sidebar.left"
        case .right: return "sidebar.right"
        case .both: return "rectangle.split.3x1"
        }
    }
}

enum FlowbarAIProvider: String, CaseIterable, Identifiable, Codable {
    case group
    case claude
    case gpt
    case gemini
    case grok
    case groq
    case local
    case custom

    /// Models that belong to the user, and so may be taught by them.
    var isOwn: Bool { self == .local || self == .custom }
    var canSearchWeb: Bool { self == .claude || self == .gpt || self == .gemini }
    /// Everything but the group.
    static var models: [FlowbarAIProvider] { allCases.filter { $0 != .group } }

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .group: return "R&D Group"
        case .claude: return "Claude"
        case .gpt: return "GPT"
        case .gemini: return "Gemini"
        case .grok: return "Grok"
        case .groq: return "Groq"
        case .local: return "Flower AI"
        case .custom: return "My AI"
        }
    }

    var shortName: String {
        switch self {
        case .group: return "R&D"
        case .claude: return "Claude"
        case .gpt: return "GPT"
        case .gemini: return "Gemini"
        case .grok: return "Grok"
        case .groq: return "Groq"
        case .local: return "Flower AI"
        case .custom: return "My AI"
        }
    }

    var subtitle: String {
        switch self {
        case .group: return "All models debate & synthesize together"
        case .claude: return "Anthropic reasoning & deep research"
        case .gpt: return "OpenAI analysis, coding & tutoring"
        case .gemini: return "Google multimodal & fast synthesis"
        case .grok: return "xAI's model. Needs a paid key."
        case .groq: return "Very fast open models, with a free plan"
        case .local: return "Free and on this Mac. No API key."
        case .custom: return "Your own model or any OpenAI-compatible service"
        }
    }

    var iconName: String? {
        switch self {
        case .group: return nil
        case .claude: return "FlowbarClaude"
        case .gpt: return "FlowbarChatGPT"
        case .gemini: return "FlowbarGemini"
        case .grok, .groq, .local, .custom: return nil
        }
    }

    var sfSymbol: String {
        switch self {
        case .group: return "point.3.connected.trianglepath.dotted"
        case .claude: return "sparkles"
        case .gpt: return "brain.head.profile"
        case .gemini: return "atom"
        case .grok: return "scribble.variable"
        case .groq: return "bolt.fill"
        case .local: return "camera.macro"
        case .custom: return "cpu"
        }
    }

    var accentColor: Color {
        switch self {
        case .group: return Color(red: 0.48, green: 0.65, blue: 1.0)
        case .claude: return Color(red: 0.88, green: 0.49, blue: 0.30)
        case .gpt: return Color(red: 0.16, green: 0.72, blue: 0.56)
        case .gemini: return Color(red: 0.35, green: 0.56, blue: 1.0)
        case .grok: return Color(red: 0.25, green: 0.27, blue: 0.32)
        case .groq: return Color(red: 0.96, green: 0.36, blue: 0.22)
        case .local: return Color(red: 0.95, green: 0.47, blue: 0.62)
        case .custom: return Color(red: 0.62, green: 0.50, blue: 0.95)
        }
    }
}

enum FlowbarSideTab: String, CaseIterable, Identifiable {
    case map
    case chat
    case teach
    case server
    case tutors
    case tools
    case apps
    case keys

    var id: String { rawValue }

    var label: String {
        switch self {
        case .map: return "Map"
        case .chat: return "AI"
        case .teach: return "Teach"
        case .server: return "Messages"
        case .tutors: return "Tutors"
        case .tools: return "Tools"
        case .apps: return "Apps"
        case .keys: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .map: return "hexagon.fill"
        case .chat: return "bubble.left.and.bubble.right.fill"
        case .teach: return "lightbulb.fill"
        case .server: return "message.fill"
        case .tutors: return "graduationcap.fill"
        case .tools: return "wrench.and.screwdriver.fill"
        case .apps: return "square.grid.2x2.fill"
        case .keys: return "gearshape.fill"
        }
    }
}

struct FlowbarTutorAgent: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var role: String
    var systemPrompt: String
    var sfSymbol: String
    var defaultProvider: FlowbarAIProvider
    var accentHex: String

    var accentColor: Color {
        Color(hexString: accentHex) ?? .accentColor
    }

    static let builtIn: [FlowbarTutorAgent] = [
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111101")!,
            name: "Research Analyst",
            role: "Deep synthesis & citations",
            systemPrompt: "You are a careful research analyst. Lead with the answer, then the strongest evidence for it and the best argument against it. Separate what is well established from what is disputed, say how sure you are, and never invent a source, number or quotation. If the answer depends on recent facts you cannot check, say so.",
            sfSymbol: "magnifyingglass.circle.fill",
            defaultProvider: .group,
            accentHex: "#5EA0FF"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
            name: "Study Tutor",
            role: "Step-by-step Socratic coach",
            systemPrompt: "You are a patient study tutor. Start from what the student already knows, explain one idea at a time in plain words, and use one short worked example. For a homework problem, give a hint and the next step rather than the finished answer, and look at the student's own attempt first. End with one question that checks understanding.",
            sfSymbol: "graduationcap.fill",
            defaultProvider: .claude,
            accentHex: "#E07D4C"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
            name: "Code Reviewer",
            role: "Architecture, bugs & speed",
            systemPrompt: "You are a senior software engineer reviewing code. List real problems first, most serious first: bugs, then security, then data loss, then speed. For each, name the line, say what goes wrong and with which input, and show the smallest fix. Leave out style remarks unless asked. If you see no real problem, say so.",
            sfSymbol: "chevron.left.forwardslash.chevron.right",
            defaultProvider: .gpt,
            accentHex: "#2AB88F"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111104")!,
            name: "Screen Explainer",
            role: "Vision & annotated screenshot guide",
            systemPrompt: "You are inspecting a user's annotated screenshot. Focus on the highlighted or marked-up region first, explain what is shown clearly, and give immediate actionable help.",
            sfSymbol: "viewfinder.circle.fill",
            defaultProvider: .gemini,
            accentHex: "#5A8FFF"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111105")!,
            name: "Exam Coach",
            role: "AP, Quiz, IXL & Khan prep",
            systemPrompt: "You are an exam coach. Ask one practice question at a time at the level of the real exam, wait for the answer, then grade it: what earned points, what was missing, and the model answer. Come back to anything the student missed. When asked for notes, give the few facts most likely to be tested.",
            sfSymbol: "checklist.checked",
            defaultProvider: .claude,
            accentHex: "#B57BFF"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111106")!,
            name: "Task Planner",
            role: "Focus blocks & action plans",
            systemPrompt: "You are a task planner. Turn the goal into a short checklist in working order, with a realistic time for each step and the deadline respected. Flag anything that blocks something else. Finish with the one step to do in the next ten minutes. Ask about the deadline if it is missing and matters.",
            sfSymbol: "calendar.badge.clock",
            defaultProvider: .gpt,
            accentHex: "#F0B43C"
        )
    ]
}

struct FlowbarChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let role: String // "user" | "assistant" | "system"
    let senderName: String
    let provider: FlowbarAIProvider
    /// Grows while an answer is still arriving.
    var text: String
    let timestamp: Date
    let attachmentBase64PNG: String?
    let agentName: String?

    init(
        id: UUID = UUID(),
        role: String,
        senderName: String,
        provider: FlowbarAIProvider,
        text: String,
        timestamp: Date = Date(),
        attachmentBase64PNG: String? = nil,
        agentName: String? = nil
    ) {
        self.id = id
        self.role = role
        self.senderName = senderName
        self.provider = provider
        self.text = text
        self.timestamp = timestamp
        self.attachmentBase64PNG = attachmentBase64PNG
        self.agentName = agentName
    }
}

struct FlowbarDCChannel: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var topic: String
    var symbol: String

    /// The newest message, as the team server reports it.
    var lastText: String?
    var lastAuthor: String?
    var lastDate: Date?

    var isPerson: Bool { symbol == "at" }

    /// "@Sam" for direct messages, "#general" for channels.
    var title: String { (isPerson ? "@" : "#") + name }

    static let defaults: [FlowbarDCChannel] = [
        FlowbarDCChannel(id: "general", name: "general", topic: "Main discussion for everyone", symbol: "bubble.left.and.text.bubble.right"),
        FlowbarDCChannel(id: "research-and-dev", name: "research-and-dev", topic: "Multi-model debates, notes, and synthesis", symbol: "flask.fill"),
        FlowbarDCChannel(id: "claude-lab", name: "claude-lab", topic: "Saved insights & prompts from Claude", symbol: "sparkles"),
        FlowbarDCChannel(id: "gpt-lab", name: "gpt-lab", topic: "Saved insights & code from GPT", symbol: "brain.head.profile"),
        FlowbarDCChannel(id: "gemini-lab", name: "gemini-lab", topic: "Saved multimodal findings from Gemini", symbol: "atom"),
        FlowbarDCChannel(id: "study-tutors", name: "study-tutors", topic: "Tutor sessions, AP prep, and exam notes", symbol: "graduationcap.fill"),
        FlowbarDCChannel(id: "screenshots", name: "screenshots", topic: "Annotated screen captures & visual questions", symbol: "camera.viewfinder")
    ]
}

struct FlowbarDCMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let channelId: String
    let author: String
    let roleTag: String // "You" | "Claude" | "GPT" | "Gemini" | "R&D Bot" | "System"
    let text: String
    let timestamp: Date
    var isPinned: Bool
    let attachmentBase64PNG: String?
    /// Sent before messages were encrypted, or not by Flower at all.
    var isUnsealed: Bool?

    init(
        id: UUID = UUID(),
        channelId: String,
        author: String,
        roleTag: String,
        text: String,
        timestamp: Date = Date(),
        isPinned: Bool = false,
        attachmentBase64PNG: String? = nil,
        isUnsealed: Bool? = nil
    ) {
        self.isUnsealed = isUnsealed
        self.id = id
        self.channelId = channelId
        self.author = author
        self.roleTag = roleTag
        self.text = text
        self.timestamp = timestamp
        self.isPinned = isPinned
        self.attachmentBase64PNG = attachmentBase64PNG
    }
}

struct FlowbarQuickApp: Identifiable, Equatable {
    let id: String
    let name: String
    let category: String
    let url: String
    let iconName: String?
    let sfSymbol: String
    let bundleIdentifier: String?
    let accentHex: String

    var accentColor: Color {
        Color(hexString: accentHex) ?? .accentColor
    }

    static let catalog: [FlowbarQuickApp] = [
        FlowbarQuickApp(id: "chatgpt", name: "ChatGPT", category: "AI", url: "https://chatgpt.com", iconName: "FlowbarChatGPT", sfSymbol: "brain.head.profile", bundleIdentifier: "com.openai.chat", accentHex: "#10A37F"),
        FlowbarQuickApp(id: "claude", name: "Claude", category: "AI", url: "https://claude.ai", iconName: "FlowbarClaude", sfSymbol: "sparkles", bundleIdentifier: "com.anthropic.claudefordesktop", accentHex: "#D97757"),
        FlowbarQuickApp(id: "gemini", name: "Gemini", category: "AI", url: "https://gemini.google.com", iconName: "FlowbarGemini", sfSymbol: "atom", bundleIdentifier: nil, accentHex: "#4C8DFF"),
        FlowbarQuickApp(id: "brave", name: "Brave", category: "Browser", url: "https://search.brave.com", iconName: nil, sfSymbol: "globe", bundleIdentifier: "com.brave.Browser", accentHex: "#FB542B"),
        FlowbarQuickApp(id: "gmail", name: "Gmail", category: "Productivity", url: "https://mail.google.com", iconName: "FlowbarGmail", sfSymbol: "envelope.fill", bundleIdentifier: nil, accentHex: "#EA4335"),
        FlowbarQuickApp(id: "spotify", name: "Spotify", category: "Media", url: "https://open.spotify.com", iconName: "FlowbarSpotify", sfSymbol: "music.note", bundleIdentifier: "com.spotify.client", accentHex: "#1DB954"),
        FlowbarQuickApp(id: "youtube", name: "YouTube", category: "Media", url: "https://www.youtube.com", iconName: "FlowbarYouTube", sfSymbol: "play.rectangle.fill", bundleIdentifier: nil, accentHex: "#FF0000"),
        FlowbarQuickApp(id: "khan", name: "Khan Academy", category: "Study", url: "https://www.khanacademy.org", iconName: "FlowbarKhanAcademy", sfSymbol: "book.closed.fill", bundleIdentifier: nil, accentHex: "#14BF96"),
        FlowbarQuickApp(id: "ixl", name: "IXL", category: "Study", url: "https://www.ixl.com", iconName: "FlowbarIXL", sfSymbol: "function", bundleIdentifier: nil, accentHex: "#55A630"),
        FlowbarQuickApp(id: "duolingo", name: "Duolingo", category: "Study", url: "https://www.duolingo.com", iconName: "FlowbarDuolingo", sfSymbol: "bird.fill", bundleIdentifier: nil, accentHex: "#58CC02"),
        FlowbarQuickApp(id: "gradeway", name: "GradeWay", category: "Study", url: "https://gradeway.com", iconName: "FlowbarGradeWay", sfSymbol: "chart.bar.fill", bundleIdentifier: nil, accentHex: "#4F8EF7"),
        FlowbarQuickApp(id: "instagram", name: "Instagram", category: "Social", url: "https://www.instagram.com", iconName: "FlowbarInstagram", sfSymbol: "camera.fill", bundleIdentifier: nil, accentHex: "#E1306C"),
        FlowbarQuickApp(id: "tiktok", name: "TikTok", category: "Social", url: "https://www.tiktok.com", iconName: "FlowbarTikTok", sfSymbol: "music.quarternote.3", bundleIdentifier: nil, accentHex: "#69C9D0")
    ]
}

final class FlowbarSettings: ObservableObject {
    static let shared = FlowbarSettings()

    private let d = UserDefaults.standard
    private enum Key {
        static let edge = "flowbar2.dockEdge"
        static let edgeHoverEnabled = "flowbar2.edgeHoverEnabled"
        static let hotkeyEnabled = "flowbar2.hotkeyEnabled"
        static let autoHide = "flowbar2.autoHide"
        static let panelWidth = "flowbar2.panelWidth"
        static let panelDimming = "flower.panelDimming"
        static let screenDimming = "flowbar2.screenDimming"
        static let warmTint = "flowbar2.warmTint"
        static let claudeKey = "flowbar2.apiKey.claude"
        static let openAIKey = "flowbar2.apiKey.openai"
        static let geminiKey = "flowbar2.apiKey.gemini"
        static let claudeModel = "flowbar2.model.claude"
        static let openAIModel = "flowbar2.model.openai"
        static let geminiModel = "flowbar2.model.gemini"
        static let discordWebhook = "flowbar2.discordWebhookURL"
        static let debateRounds = "flowbar2.groupDebateSynthesis"
        static let customTutors = "flowbar2.customTutors"
        static let localEnabled = "flowbar2.local.enabled"
        static let localModel = "flowbar2.model.local"
        static let miniBot = "flowbar2.miniBot"
        static let customURL = "flowbar2.custom.url"
        static let customModel = "flowbar2.model.custom"
        static let customKey = "flowbar2.apiKey.custom"
        static let grokKey = "flower.apiKey.grok"
        static let grokModel = "flower.model.grok"
        static let localEngine = "flower.localEngine"
        static let groqKey = "flowbar2.apiKey.groq"
        static let groqModel = "flowbar2.model.groq"
        static let fastAnswers = "flowbar2.fastAnswers"
        static let webSearch = "flowbar2.webSearch"
        static let haptics = "flowbar2.haptics"
        static let worldClocks = "flowbar2.worldClocks"
        static let snow = "flower.snow"
        static let lights = "flower.lights"
    }

    @Published var dockEdge: FlowbarDockEdge {
        didSet { d.set(dockEdge.rawValue, forKey: Key.edge) }
    }
    @Published var edgeHoverEnabled: Bool {
        didSet { d.set(edgeHoverEnabled, forKey: Key.edgeHoverEnabled) }
    }
    @Published var hotkeyEnabled: Bool {
        didSet {
            d.set(hotkeyEnabled, forKey: Key.hotkeyEnabled)
            FlowbarSideDockController.shared.syncHotKeys()
        }
    }
    @Published var autoHide: Bool {
        didSet { d.set(autoHide, forKey: Key.autoHide) }
    }
    @Published var panelWidth: Double {
        didSet { d.set(panelWidth, forKey: Key.panelWidth) }
    }
    @Published var panelDimming: Double {
        didSet { d.set(panelDimming, forKey: Key.panelDimming) }
    }
    @Published var screenDimming: Double {
        didSet {
            d.set(screenDimming, forKey: Key.screenDimming)
            FlowbarDimmingController.shared.apply(dim: screenDimming, warmTint: warmTint)
        }
    }
    @Published var warmTint: Double {
        didSet {
            d.set(warmTint, forKey: Key.warmTint)
            FlowbarDimmingController.shared.apply(dim: screenDimming, warmTint: warmTint)
        }
    }
    @Published var claudeAPIKey: String {
        didSet { FlowbarKeychain.setString(claudeAPIKey, for: Key.claudeKey) }
    }
    @Published var openAIAPIKey: String {
        didSet { FlowbarKeychain.setString(openAIAPIKey, for: Key.openAIKey) }
    }
    @Published var geminiAPIKey: String {
        didSet { FlowbarKeychain.setString(geminiAPIKey, for: Key.geminiKey) }
    }
    @Published var claudeModel: String {
        didSet { d.set(claudeModel, forKey: Key.claudeModel) }
    }
    @Published var openAIModel: String {
        didSet { d.set(openAIModel, forKey: Key.openAIModel) }
    }
    @Published var geminiModel: String {
        didSet { d.set(geminiModel, forKey: Key.geminiModel) }
    }
    @Published var discordWebhookURL: String {
        didSet { FlowbarKeychain.setString(discordWebhookURL, for: Key.discordWebhook) }
    }
    @Published var groupDebateSynthesis: Bool {
        didSet { d.set(groupDebateSynthesis, forKey: Key.debateRounds) }
    }
    @Published var customTutors: [FlowbarTutorAgent] {
        didSet { saveCustomTutors() }
    }

    @Published var localEnabled: Bool {
        didSet { d.set(localEnabled, forKey: Key.localEnabled) }
    }
    @Published var localModel: String {
        didSet { d.set(localModel, forKey: Key.localModel) }
    }
    @Published var customURL: String {
        didSet { d.set(customURL, forKey: Key.customURL) }
    }
    @Published var customModel: String {
        didSet { d.set(customModel, forKey: Key.customModel) }
    }
    @Published var customAPIKey: String {
        didSet { FlowbarKeychain.setString(customAPIKey, for: Key.customKey) }
    }
    @Published var grokAPIKey: String {
        didSet { FlowbarKeychain.setString(grokAPIKey, for: Key.grokKey) }
    }
    @Published var grokModel: String {
        didSet { d.set(grokModel, forKey: Key.grokModel) }
    }
    @Published var localEngine: FlowerLocalEngine {
        didSet { d.set(localEngine.rawValue, forKey: Key.localEngine) }
    }
    @Published var groqAPIKey: String {
        didSet { FlowbarKeychain.setString(groqAPIKey, for: Key.groqKey) }
    }
    @Published var groqModel: String {
        didSet { d.set(groqModel, forKey: Key.groqModel) }
    }
    /// Short answers and as little thinking as the model allows.
    @Published var fastAnswers: Bool {
        didSet { d.set(fastAnswers, forKey: Key.fastAnswers) }
    }
    @Published var webSearch: Bool {
        didSet { d.set(webSearch, forKey: Key.webSearch) }
    }
    @Published var hapticsEnabled: Bool {
        didSet { d.set(hapticsEnabled, forKey: Key.haptics) }
    }
    /// Falling snow, and snow on the ground to roll into balls.
    @Published var snowEnabled: Bool {
        didSet {
            d.set(snowEnabled, forKey: Key.snow)
            FlowerSnow.shared.sync()
        }
    }
    @Published var lightsEnabled: Bool {
        didSet {
            d.set(lightsEnabled, forKey: Key.lights)
            FlowerSnow.shared.sync()
        }
    }
    @Published var worldClocks: [String] {
        didSet { d.set(worldClocks, forKey: Key.worldClocks) }
    }
    @Published var miniBotEnabled: Bool {
        didSet {
            d.set(miniBotEnabled, forKey: Key.miniBot)
            FlowbarMiniBot.shared.sync()
        }
    }

    var allTutors: [FlowbarTutorAgent] {
        FlowbarTutorAgent.builtIn + customTutors
    }

    func hasKey(for provider: FlowbarAIProvider) -> Bool {
        switch provider {
        case .claude: return !claudeAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .gpt: return !openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .gemini: return !geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .grok: return !grokAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .groq: return !groqAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .local: return localEnabled && (localEngine == .ollama || FlowerLocalAI.shared.isReady)
        case .custom:
            return FlowbarServerClient.url(from: customURL) != nil
                && !customModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .group: return FlowbarAIProvider.models.contains { hasKey(for: $0) }
        }
    }

    var configuredModelCount: Int {
        FlowbarAIProvider.models.filter { hasKey(for: $0) }.count
    }

    private init() {
        self.customURL = d.string(forKey: Key.customURL) ?? ""
        self.customModel = d.string(forKey: Key.customModel) ?? ""
        self.customAPIKey = FlowbarKeychain.string(Key.customKey)
        self.grokAPIKey = FlowbarKeychain.string(Key.grokKey)
        self.grokModel = d.string(forKey: Key.grokModel) ?? "grok-4.6"
        // Whoever already used Ollama keeps it.
        self.localEngine = FlowerLocalEngine(rawValue: d.string(forKey: Key.localEngine) ?? "")
            ?? (d.bool(forKey: Key.localEnabled) ? .ollama : .trained)
        self.groqAPIKey = FlowbarKeychain.string(Key.groqKey)
        self.groqModel = d.string(forKey: Key.groqModel) ?? "openai/gpt-oss-120b"
        self.fastAnswers = d.object(forKey: Key.fastAnswers) == nil ? true : d.bool(forKey: Key.fastAnswers)
        self.webSearch = d.bool(forKey: Key.webSearch)
        self.hapticsEnabled = d.object(forKey: Key.haptics) == nil ? true : d.bool(forKey: Key.haptics)
        // On by itself in December, until the user decides.
        let isDecember = Calendar.current.component(.month, from: Date()) == 12
        self.snowEnabled = d.object(forKey: Key.snow) == nil ? isDecember : d.bool(forKey: Key.snow)
        self.lightsEnabled = d.object(forKey: Key.lights) == nil ? isDecember : d.bool(forKey: Key.lights)
        self.worldClocks = d.stringArray(forKey: Key.worldClocks) ?? ["America/New_York", "Europe/London", "Asia/Tokyo"]
        self.localEnabled = d.bool(forKey: Key.localEnabled)
        self.localModel = d.string(forKey: Key.localModel) ?? "gemma3"
        self.miniBotEnabled = d.object(forKey: Key.miniBot) == nil ? true : d.bool(forKey: Key.miniBot)
        self.dockEdge = FlowbarDockEdge(rawValue: d.string(forKey: Key.edge) ?? "right") ?? .right
        self.edgeHoverEnabled = d.object(forKey: Key.edgeHoverEnabled) == nil ? true : d.bool(forKey: Key.edgeHoverEnabled)
        self.hotkeyEnabled = d.object(forKey: Key.hotkeyEnabled) == nil ? true : d.bool(forKey: Key.hotkeyEnabled)
        self.autoHide = d.bool(forKey: Key.autoHide)
        let savedWidth = d.double(forKey: Key.panelWidth)
        self.panelWidth = savedWidth >= 340 ? savedWidth : 420
        self.panelDimming = d.double(forKey: Key.panelDimming)
        self.screenDimming = d.double(forKey: Key.screenDimming)
        self.warmTint = d.double(forKey: Key.warmTint)
        self.claudeAPIKey = FlowbarKeychain.migratedString(Key.claudeKey, defaultsKey: Key.claudeKey)
        self.openAIAPIKey = FlowbarKeychain.migratedString(Key.openAIKey, defaultsKey: Key.openAIKey)
        self.geminiAPIKey = FlowbarKeychain.migratedString(Key.geminiKey, defaultsKey: Key.geminiKey)
        self.claudeModel = d.string(forKey: Key.claudeModel) ?? "claude-sonnet-5-6"
        self.openAIModel = d.string(forKey: Key.openAIModel) ?? "gpt-6.2-sol"
        self.geminiModel = d.string(forKey: Key.geminiModel) ?? FlowbarAIService.quickGeminiModel
        self.discordWebhookURL = FlowbarKeychain.migratedString(Key.discordWebhook, defaultsKey: Key.discordWebhook)
        self.groupDebateSynthesis = d.object(forKey: Key.debateRounds) == nil ? true : d.bool(forKey: Key.debateRounds)
        if let data = d.data(forKey: Key.customTutors),
           let decoded = try? JSONDecoder().decode([FlowbarTutorAgent].self, from: data) {
            self.customTutors = decoded
        } else {
            self.customTutors = []
        }
    }

    private func saveCustomTutors() {
        if let data = try? JSONEncoder().encode(customTutors) {
            d.set(data, forKey: Key.customTutors)
        }
    }
}

enum FlowbarIconLoader {
    private static var cache: [String: NSImage] = [:]

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] { return cached }
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "FlowbarIcons"),
           let img = NSImage(contentsOf: url) {
            cache[name] = img
            return img
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            cache[name] = img
            return img
        }
        return nil
    }
}

extension Color {
    init?(hexString: String) {
        var cleaned = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
