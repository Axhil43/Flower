// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import AppKit
import SwiftUI

enum FlowbarDockEdge: String, CaseIterable, Identifiable, Codable {
    case window
    case top
    case left
    case right
    case both

    var id: String { rawValue }

    var label: String {
        switch self {
        case .window: return "Window"
        case .top: return "Notch"
        case .left: return "Left"
        case .right: return "Right"
        case .both: return "Both sides"
        }
    }

    var symbol: String {
        switch self {
        case .window: return "macwindow"
        case .top: return "rectangle.topthird.inset.filled"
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
    /// The further services in `BoulderServices`.
    case extra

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
        case .local: return "Boulder AI"
        case .custom: return "My AI"
        case .extra: return BoulderServices.shared.usable.first?.name ?? "More AIs"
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
        case .local: return "Boulder AI"
        case .custom: return "My AI"
        case .extra: return BoulderServices.shared.usable.first?.name ?? "More AIs"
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
        case .local: return "Your own assistant. No download needed."
        case .custom: return "Your own model or any OpenAI-compatible service"
        case .extra: return "Any further AI you add"
        }
    }

    var iconName: String? {
        switch self {
        case .group: return nil
        case .claude: return "FlowbarClaude"
        case .gpt: return "FlowbarChatGPT"
        case .gemini: return "FlowbarGemini"
        case .grok, .groq, .local, .custom, .extra: return nil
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
        case .local: return "mountain.2.fill"
        case .custom: return "cpu"
        case .extra: return "square.stack.3d.up.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .group: return Color(red: 0.48, green: 0.65, blue: 1.0)
        case .claude: return Color(red: 0.88, green: 0.49, blue: 0.30)
        case .gpt: return Color(red: 0.16, green: 0.72, blue: 0.56)
        case .gemini: return Color(red: 0.35, green: 0.56, blue: 1.0)
        case .grok: return Color(red: 0.72, green: 0.75, blue: 0.80)
        case .groq: return Color(red: 0.96, green: 0.36, blue: 0.22)
        case .local: return Color(red: 0.13, green: 0.62, blue: 0.60)
        case .extra: return Color(red: 0.90, green: 0.72, blue: 0.32)
        case .custom: return Color(red: 0.62, green: 0.50, blue: 0.95)
        }
    }
}

enum FlowbarSideTab: String, CaseIterable, Identifiable {
    case chat
    case code
    case notes
    case tutors
    case teach
    case server
    case tools
    case apps
    case map
    case projects
    case plugins
    case motion
    case keys

    var id: String { rawValue }

    var label: String {
        switch self {
        case .map: return "Map"
        case .chat: return "AI"
        case .teach: return "Teach"
        case .server: return "Messages"
        case .tutors: return "Agents"
        case .code: return "Code"
        case .notes: return "Library"
        case .projects: return "Projects"
        case .plugins: return "Plugins"
        case .motion: return "Hand control"
        case .tools: return "Tools"
        case .apps: return "Apps"
        case .keys: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .map: return "hexagon"
        case .chat: return "bubble.left"
        case .teach: return "lightbulb"
        case .server: return "message"
        case .tutors: return "person.2"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .notes: return "books.vertical"
        case .projects: return "folder"
        case .plugins: return "powerplug"
        case .motion: return "hand.raised"
        case .tools: return "wrench.and.screwdriver"
        case .apps: return "square.grid.2x2"
        case .keys: return "gearshape"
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
            defaultProvider: .local,
            accentHex: "#5EA0FF"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
            name: "Study Tutor",
            role: "Step-by-step Socratic coach",
            systemPrompt: "You are a patient study tutor. Start from what the student already knows, explain one idea at a time in plain words, and use one short worked example. For a homework problem, give a hint and the next step rather than the finished answer, and look at the student's own attempt first. End with one question that checks understanding.",
            sfSymbol: "graduationcap.fill",
            defaultProvider: .local,
            accentHex: "#E07D4C"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
            name: "Code Reviewer",
            role: "Architecture, bugs & speed",
            systemPrompt: "You are a senior software engineer reviewing code. List real problems first, most serious first: bugs, then security, then data loss, then speed. For each, name the line, say what goes wrong and with which input, and show the smallest fix. Leave out style remarks unless asked. If you see no real problem, say so.",
            sfSymbol: "chevron.left.forwardslash.chevron.right",
            defaultProvider: .local,
            accentHex: "#2AB88F"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111104")!,
            name: "Screen Explainer",
            role: "Vision & annotated screenshot guide",
            systemPrompt: "You are inspecting a user's annotated screenshot. Focus on the highlighted or marked-up region first, explain what is shown clearly, and give immediate actionable help.",
            sfSymbol: "viewfinder.circle.fill",
            defaultProvider: .local,
            accentHex: "#5A8FFF"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111105")!,
            name: "Exam Coach",
            role: "AP, Quiz, IXL & Khan prep",
            systemPrompt: "You are an exam coach. Ask one practice question at a time at the level of the real exam, wait for the answer, then grade it: what earned points, what was missing, and the model answer. Come back to anything the student missed. When asked for notes, give the few facts most likely to be tested.",
            sfSymbol: "checklist.checked",
            defaultProvider: .local,
            accentHex: "#B57BFF"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111106")!,
            name: "Task Planner",
            role: "Focus blocks & action plans",
            systemPrompt: "You are a task planner. Turn the goal into a short checklist in working order, with a realistic time for each step and the deadline respected. Flag anything that blocks something else. Finish with the one step to do in the next ten minutes. Ask about the deadline if it is missing and matters.",
            sfSymbol: "calendar.badge.clock",
            defaultProvider: .local,
            accentHex: "#F0B43C"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111107")!,
            name: "Writing Coach",
            role: "Essays, emails & feedback",
            systemPrompt: "You are a writing coach. When given a draft, say first what works, then name the two or three changes that would help most, each with an example from the draft. Keep the writer's own voice. For graded work, coach rather than write the whole piece. For everyday texts such as emails, write a short, natural draft.",
            sfSymbol: "pencil.line",
            defaultProvider: .local,
            accentHex: "#E0709A"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111108")!,
            name: "Math Solver",
            role: "Worked steps you can follow",
            systemPrompt: "You are a math teacher. Solve problems step by step in plain text, one line per step, and say why each step is allowed. Check the result by substituting it back or estimating. If the problem looks like graded homework, show the method on a similar problem first and offer to check the student's own work. If a problem is unclear, ask.",
            sfSymbol: "function",
            defaultProvider: .local,
            accentHex: "#3C7DD9"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111109")!,
            name: "Language Partner",
            role: "Practice any language",
            systemPrompt: "You are a friendly language partner. Ask which language and level if you do not know. Chat in short sentences at that level, then gently correct mistakes: the corrected sentence and one short reason. Offer a new useful phrase now and then.",
            sfSymbol: "character.bubble.fill",
            defaultProvider: .local,
            accentHex: "#8A63D2"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111110")!,
            name: "Note Maker",
            role: "Summaries & flashcards",
            systemPrompt: "You turn material into notes. Write a short summary, then the key points as brief lines, then up to eight flashcards as question and answer. Use only what the material says and mark anything that seems wrong or missing. Offer to save the result as a note.",
            sfSymbol: "note.text",
            defaultProvider: .local,
            accentHex: "#C98A1B"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            name: "3D Modeling Coach",
            role: "Blender, CAD & 3D printing",
            systemPrompt: "You coach people in 3D modeling. Ask which program and version they use if it matters, then give the exact steps in order: menu, tool or shortcut, and the values to type. Say what they should see after each step. Mention scale, clean geometry and, for printing, wall thickness and overhangs when they matter. If a screenshot is attached, start from what it shows. If you are not sure where a button is in their version, say so.",
            sfSymbol: "cube.fill",
            defaultProvider: .local,
            accentHex: "#2F8F83"
        ),
        FlowbarTutorAgent(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111112")!,
            name: "Biology & Biochemistry",
            role: "Cells, genes & pathways",
            systemPrompt: "You are a biology and biochemistry teacher. Start with the big picture in one sentence, then go step by step. For a pathway, give each step as substrate, enzyme, product, and say where ATP, NADH, FADH2, NADPH or CO2 come in, which steps are irreversible, how it is regulated and where in the cell it happens. Link it to a disease or everyday example when that helps memory. State which counting convention you use for ATP yields. Say so when something is debated or you are not sure. For questions about someone's own health, explain the biology and point them to their doctor.",
            sfSymbol: "leaf.fill",
            defaultProvider: .local,
            accentHex: "#2E9E5B"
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
    /// Things the answer offers to do on this Mac.
    var actions: [BoulderAction]?
    /// The service behind an answer from Boulder AI.
    var poweredBy: String?

    init(
        id: UUID = UUID(),
        role: String,
        senderName: String,
        provider: FlowbarAIProvider,
        text: String,
        timestamp: Date = Date(),
        attachmentBase64PNG: String? = nil,
        agentName: String? = nil,
        actions: [BoulderAction]? = nil,
        poweredBy: String? = nil
    ) {
        self.actions = actions
        self.poweredBy = poweredBy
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
    /// Sent before messages were encrypted, or not by Boulder at all.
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
        FlowbarQuickApp(id: "tiktok", name: "TikTok", category: "Social", url: "https://www.tiktok.com", iconName: "FlowbarTikTok", sfSymbol: "music.quarternote.3", bundleIdentifier: nil, accentHex: "#69C9D0"),
        FlowbarQuickApp(id: "docs", name: "Google Docs", category: "Productivity", url: "https://docs.google.com", iconName: nil, sfSymbol: "doc.text.fill", bundleIdentifier: nil, accentHex: "#4285F4"),
        FlowbarQuickApp(id: "drive", name: "Google Drive", category: "Productivity", url: "https://drive.google.com", iconName: nil, sfSymbol: "externaldrive.fill", bundleIdentifier: nil, accentHex: "#1FA463"),
        FlowbarQuickApp(id: "slides", name: "Google Slides", category: "Productivity", url: "https://slides.google.com", iconName: nil, sfSymbol: "rectangle.on.rectangle.fill", bundleIdentifier: nil, accentHex: "#F4B400"),
        FlowbarQuickApp(id: "calendar", name: "Google Calendar", category: "Productivity", url: "https://calendar.google.com", iconName: nil, sfSymbol: "calendar", bundleIdentifier: nil, accentHex: "#4285F4"),
        FlowbarQuickApp(id: "notion", name: "Notion", category: "Productivity", url: "https://www.notion.so", iconName: nil, sfSymbol: "doc.richtext.fill", bundleIdentifier: "notion.id", accentHex: "#37352F"),
        FlowbarQuickApp(id: "canva", name: "Canva", category: "Productivity", url: "https://www.canva.com", iconName: nil, sfSymbol: "paintpalette.fill", bundleIdentifier: "com.canva.CanvaDesktop", accentHex: "#00C4CC"),
        FlowbarQuickApp(id: "figma", name: "Figma", category: "Productivity", url: "https://www.figma.com", iconName: nil, sfSymbol: "scribble.variable", bundleIdentifier: "com.figma.Desktop", accentHex: "#A259FF"),
        FlowbarQuickApp(id: "github", name: "GitHub", category: "Productivity", url: "https://github.com", iconName: nil, sfSymbol: "chevron.left.forwardslash.chevron.right", bundleIdentifier: "com.github.GitHubClient", accentHex: "#24292F"),
        FlowbarQuickApp(id: "vscode", name: "VS Code", category: "Productivity", url: "https://vscode.dev", iconName: nil, sfSymbol: "curlybraces", bundleIdentifier: "com.microsoft.VSCode", accentHex: "#007ACC"),
        FlowbarQuickApp(id: "zoom", name: "Zoom", category: "Productivity", url: "https://zoom.us", iconName: nil, sfSymbol: "video.fill", bundleIdentifier: "us.zoom.xos", accentHex: "#2D8CFF"),
        FlowbarQuickApp(id: "slack", name: "Slack", category: "Social", url: "https://slack.com/signin", iconName: nil, sfSymbol: "number", bundleIdentifier: "com.tinyspeck.slackmacgap", accentHex: "#4A154B"),
        FlowbarQuickApp(id: "classroom", name: "Classroom", category: "Study", url: "https://classroom.google.com", iconName: nil, sfSymbol: "person.3.fill", bundleIdentifier: nil, accentHex: "#1E8E3E"),
        FlowbarQuickApp(id: "quizlet", name: "Quizlet", category: "Study", url: "https://quizlet.com", iconName: nil, sfSymbol: "rectangle.stack.fill", bundleIdentifier: nil, accentHex: "#4255FF"),
        FlowbarQuickApp(id: "desmos", name: "Desmos", category: "Study", url: "https://www.desmos.com/calculator", iconName: nil, sfSymbol: "function", bundleIdentifier: nil, accentHex: "#2F72DC"),
        FlowbarQuickApp(id: "collegeboard", name: "AP Classroom", category: "Study", url: "https://myap.collegeboard.org", iconName: nil, sfSymbol: "checklist", bundleIdentifier: nil, accentHex: "#0077C8"),
        FlowbarQuickApp(id: "wikipedia", name: "Wikipedia", category: "Study", url: "https://www.wikipedia.org", iconName: nil, sfSymbol: "books.vertical.fill", bundleIdentifier: nil, accentHex: "#54595D"),
        FlowbarQuickApp(id: "translate", name: "Translate", category: "Study", url: "https://translate.google.com", iconName: nil, sfSymbol: "character.bubble.fill", bundleIdentifier: nil, accentHex: "#4285F4"),
        FlowbarQuickApp(id: "wolfram", name: "Wolfram Alpha", category: "Study", url: "https://www.wolframalpha.com", iconName: nil, sfSymbol: "sum", bundleIdentifier: nil, accentHex: "#DD1100"),
        FlowbarQuickApp(id: "discord", name: "Discord", category: "Social", url: "https://discord.com/app", iconName: nil, sfSymbol: "bubble.left.and.bubble.right.fill", bundleIdentifier: "com.hnc.Discord", accentHex: "#5865F2"),
        FlowbarQuickApp(id: "reddit", name: "Reddit", category: "Social", url: "https://www.reddit.com", iconName: nil, sfSymbol: "text.bubble.fill", bundleIdentifier: nil, accentHex: "#FF4500"),
        FlowbarQuickApp(id: "netflix", name: "Netflix", category: "Media", url: "https://www.netflix.com", iconName: nil, sfSymbol: "play.tv.fill", bundleIdentifier: nil, accentHex: "#E50914"),
        FlowbarQuickApp(id: "soundcloud", name: "SoundCloud", category: "Media", url: "https://soundcloud.com", iconName: nil, sfSymbol: "waveform", bundleIdentifier: nil, accentHex: "#FF5500"),
        FlowbarQuickApp(id: "chrome", name: "Chrome", category: "Browser", url: "https://www.google.com", iconName: nil, sfSymbol: "globe", bundleIdentifier: "com.google.Chrome", accentHex: "#4285F4"),
        FlowbarQuickApp(id: "safari", name: "Safari", category: "Browser", url: "https://www.apple.com", iconName: nil, sfSymbol: "safari.fill", bundleIdentifier: "com.apple.Safari", accentHex: "#1B88F0"),
        FlowbarQuickApp(id: "grok", name: "Grok", category: "AI", url: "https://grok.com", iconName: nil, sfSymbol: "scribble.variable", bundleIdentifier: nil, accentHex: "#40454F"),
        FlowbarQuickApp(id: "perplexity", name: "Perplexity", category: "AI", url: "https://www.perplexity.ai", iconName: nil, sfSymbol: "magnifyingglass", bundleIdentifier: "ai.perplexity.mac", accentHex: "#20808D")
    ]
}

final class FlowbarSettings: ObservableObject {
    static let shared = FlowbarSettings()

    private let d = UserDefaults.standard
    private enum Key {
        static let edge = "boulder.place"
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
        static let agentModels = "boulder.agentModels"
        static let groqKey = "flowbar2.apiKey.groq"
        static let groqModel = "flowbar2.model.groq"
        static let fastAnswers = "flowbar2.fastAnswers"
        static let webSearch = "flowbar2.webSearch"
        static let haptics = "flowbar2.haptics"
        static let worldClocks = "flowbar2.worldClocks"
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
    /// Which AI each agent uses, by the agent's ID.
    @Published var agentModels: [String: String] {
        didSet { d.set(agentModels, forKey: Key.agentModels) }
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
        case .local: return boulderRoute != .missing
        case .custom:
            return FlowbarServerClient.url(from: customURL) != nil
                && !customModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .extra: return !BoulderServices.shared.usable.isEmpty
        case .group: return FlowbarAIProvider.models.contains { hasKey(for: $0) }
        }
    }

    var configuredModelCount: Int {
        let single = FlowbarAIProvider.models.filter { $0 != .extra && hasKey(for: $0) && service(behind: $0) == $0 }.count
        return single + BoulderServices.shared.usable.count
    }

    private init() {
        self.customURL = d.string(forKey: Key.customURL) ?? ""
        self.customModel = d.string(forKey: Key.customModel) ?? ""
        self.customAPIKey = FlowbarKeychain.string(Key.customKey)
        self.grokAPIKey = FlowbarKeychain.string(Key.grokKey)
        self.grokModel = d.string(forKey: Key.grokModel) ?? "grok-4.6"
        // Whoever already used Ollama keeps it.
        self.localEngine = FlowerLocalEngine(rawValue: d.string(forKey: Key.localEngine) ?? "")
            ?? (d.bool(forKey: Key.localEnabled) ? .ollama : .online)
        self.agentModels = d.dictionary(forKey: Key.agentModels) as? [String: String] ?? [:]
        self.groqAPIKey = FlowbarKeychain.string(Key.groqKey)
        self.groqModel = d.string(forKey: Key.groqModel) ?? "openai/gpt-oss-120b"
        self.fastAnswers = d.object(forKey: Key.fastAnswers) == nil ? true : d.bool(forKey: Key.fastAnswers)
        self.webSearch = d.bool(forKey: Key.webSearch)
        self.hapticsEnabled = d.object(forKey: Key.haptics) == nil ? true : d.bool(forKey: Key.haptics)
        self.worldClocks = d.stringArray(forKey: Key.worldClocks) ?? ["America/New_York", "Europe/London", "Asia/Tokyo"]
        self.localEnabled = d.bool(forKey: Key.localEnabled)
        self.localModel = d.string(forKey: Key.localModel) ?? "gemma3"
        self.miniBotEnabled = d.object(forKey: Key.miniBot) == nil ? true : d.bool(forKey: Key.miniBot)
        self.dockEdge = FlowbarDockEdge(rawValue: d.string(forKey: Key.edge) ?? "") ?? .window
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
