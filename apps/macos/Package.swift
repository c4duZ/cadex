// swift-tools-version: 6.0
//
// Each feature is its own Swift module: only what it marks `public` is
// visible to the others, so "use a feature only through its entry point"
// is enforced by the compiler (see ../../CLAUDE.md).

import PackageDescription

/// libcadex.a, built by `zig build` in core/ (run `make core` first).
let coreLibDir = Context.packageDirectory + "/../../core/zig-out/lib"

let package = Package(
    name: "Cadex",
    platforms: [.macOS(.v13)],
    targets: [
        // The core's C API (core/include/cadex.h) as a Swift module.
        .systemLibrary(name: "CCadex", path: "shared/core-bridge"),

        // Phosphor icons for every feature (docs/adr/0008-phosphor-icons.md).
        .target(
            name: "AgentBand",
            path: "shared/agent-band",
            exclude: ["CLAUDE.md"]
        ),
        .target(
            name: "Icons",
            path: "shared/icons",
            exclude: ["CLAUDE.md", "Resources/LICENSE-Phosphor.txt", "Resources/LICENSE-MaterialIconTheme.txt", "tests"],
            resources: [.copy("Resources/Phosphor-Regular.ttf"), .copy("Resources/Phosphor-Fill.ttf"), .copy("Resources/FileIcons"), .copy("Resources/ProviderLogos")]
        ),
        // PNGs an agent can open, removed after a week: pasted images
        // (terminal) and pictures of picked elements (preview).
        .target(
            name: "TempImages",
            path: "shared/temp-images",
            exclude: ["CLAUDE.md", "tests"]
        ),
        // The interface's texts in English or Portuguese (ADR 0015).
        .target(
            name: "Strings",
            dependencies: ["CCadex"],
            path: "shared/strings",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The interface's zoom, density and font, apart from the terminal's (plan 15, phase D).
        .target(
            name: "UILooks",
            path: "shared/looks",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The app's one sign of state (docs/adr/0035-work-frame.md, plan 25 phase D).
        .target(
            name: "StateGlyph",
            dependencies: ["Strings", "UILooks"],
            path: "shared/state-glyph",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The popup menus in the look of ⌘K (right click, "+", status bar).
        .target(
            name: "Menus",
            dependencies: ["Icons", "Strings", "UILooks"],
            path: "shared/menus",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "Power",
            dependencies: ["CommandPalette", "Strings"],
            path: "features/power",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // Check, download and install a newer Cadex (docs/adr/0016-in-app-updates.md).
        .target(
            name: "Updates",
            dependencies: ["CommandPalette", "Strings", "UILooks"],
            path: "features/updates",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "Themes",
            dependencies: ["Strings"],
            path: "features/themes",
            exclude: ["CLAUDE.md", "tests"],
            resources: [.copy("Resources/catalog.json")],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "Settings",
            dependencies: ["Themes", "CommandPalette", "Customize", "Shortcuts", "Icons", "Strings"],
            path: "features/settings",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The Customize window: show, hide and drag things into place (sidebar, status bar).
        .target(
            name: "Customize",
            dependencies: ["Icons", "Strings", "UILooks"],
            path: "shared/customize",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The servers of ~/.ssh/config, and whether each answers (docs/spec/ssh.md).
        .target(
            name: "SSH",
            dependencies: ["CommandPalette", "Icons", "Menus", "Strings", "UILooks"],
            path: "features/ssh",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The tailnet's machines, by the owner's own Tailscale (docs/spec/machines.md, ADR 0030).
        .target(name: "Machines", dependencies: ["CommandPalette", "Icons", "Menus", "Strings", "UILooks"], path: "features/machines",
                exclude: ["CLAUDE.md", "tests"], swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]),
        // The Cadex Web: the page the phone opens on the tailnet (docs/spec/web.md, ADR 0043).
        .target(name: "Web", dependencies: ["CommandPalette", "Strings"], path: "features/web",
                exclude: ["CLAUDE.md", "tests"], resources: [.copy("page")],
                swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]),
        // The robot's sessions on the Grok Bot's machine, read only (docs/spec/bots.md, ADR 0051).
        .target(name: "Bots", dependencies: ["CommandPalette", "Icons", "StateGlyph", "Strings", "Tabs", "UILooks"], path: "features/bots", exclude: ["CLAUDE.md", "tests"],
                swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]),
        // Races, runs and automations: many agents at once (docs/spec/orchestration.md, ADR 0033).
        .target(name: "Orchestration", dependencies: ["CommandPalette", "Icons", "Menus", "SessionKit", "Strings", "Tabs", "StateGlyph", "UILooks"], path: "features/orchestration", exclude: ["CLAUDE.md", "tests"],
                linkerSettings: [.linkedLibrary("sqlite3")]),
        // What a session opened by Cadex gets: --settings, --plugin-dir,
        // --mcp-config and the tab's environment (docs/adr/0021-cadex-managed-accounts.md).
        .target(
            name: "SessionKit",
            path: "shared/session-kit",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // Full-text search in one SQLite file, the system's own with FTS5 (agents' history, memory).
        .target(
            name: "TextIndex",
            path: "shared/text-index",
            exclude: ["CLAUDE.md", "tests"],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        // The app's socket: where the sessions Cadex opened talk to it (docs/adr/0022-terminal-daemon.md).
        // The agent operates other apps by accessibility (docs/adr/0026-computer-use.md).
        .target(
            name: "Review",
            dependencies: ["CommandPalette", "Icons", "Strings"],
            path: "features/review",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "ComputerUse",
            dependencies: ["AgentBand", "CommandPalette", "Strings", "TempImages"],
            path: "features/computer-use",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "AgentTools",
            dependencies: ["SessionKit", "CommandPalette", "Strings"],
            path: "features/agent-tools",
            exclude: ["CLAUDE.md", "tests", "plugin"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The project memory's part in the sessions and the engine's warm-up (docs/adr/0028-project-memory.md).
        .target(name: "Memory", dependencies: ["SessionKit", "CommandPalette", "Customize", "Icons", "Menus", "Strings", "Tabs", "UILooks"],
                path: "features/memory", exclude: ["CLAUDE.md", "tests"],
                swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
                linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        // A task's worktree: made, opened and taken away (docs/spec/worktrees.md).
        .target(
            name: "Worktrees",
            dependencies: ["CCadex", "CommandPalette", "Icons", "Menus", "Strings", "UILooks"],
            path: "features/worktrees",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        // The agents running on this Mac, read only (docs/adr/0019-agents-observe-only.md).
        .target(
            name: "Agents",
            dependencies: ["CommandPalette", "Icons", "Menus", "SessionKit", "StateGlyph", "Strings", "Tabs", "TextIndex", "UILooks"],
            path: "features/agents",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The home screen: the prompt, the four cards, the recent projects (docs/spec/home.md).
        .target(
            name: "Home",
            dependencies: ["Icons", "Menus", "Strings", "UILooks"],
            path: "features/home",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The column on the right: Changes, Files, History and Memory (docs/spec/inspector.md).
        .target(
            name: "Inspector",
            dependencies: ["Icons", "Menus", "Strings", "UILooks"],
            path: "features/inspector",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        // The column on the left: icons on top, the chosen page below (docs/spec/sidebar.md).
        .target(
            name: "Sidebar",
            dependencies: ["CommandPalette", "Customize", "Icons", "Menus", "StateGlyph", "Strings", "UILooks"],
            path: "features/sidebar",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "StatusBar",
            dependencies: ["CommandPalette", "Customize", "Icons", "Menus", "Strings", "UILooks"],
            path: "features/status-bar",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "CommandPalette",
            dependencies: ["CCadex", "Icons", "Menus", "Strings", "UILooks"],
            path: "features/command-palette",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "Shortcuts",
            dependencies: ["CommandPalette", "Strings", "UILooks"],
            path: "features/shortcuts",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "Terminal",
            dependencies: ["CCadex", "CommandPalette", "Icons", "Menus", "Strings", "TempImages"],
            path: "features/terminal",
            exclude: ["CLAUDE.md", "tests", "shell-integration"],
            // @testable access for the feature's test executable.
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "Tabs",
            dependencies: ["Terminal", "CommandPalette", "Icons", "Menus", "StateGlyph", "Strings", "UILooks"],
            path: "features/tabs",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "Explorer",
            dependencies: ["CCadex", "CommandPalette", "Icons", "Menus", "Strings", "UILooks"],
            path: "features/explorer",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "Search",
            dependencies: ["CCadex", "CommandPalette", "Icons", "Strings"],
            path: "features/search",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "Editor",
            dependencies: ["CCadex", "CommandPalette", "Icons", "Tabs", "Strings", "UILooks"],
            path: "features/editor",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "Markdown",
            dependencies: ["CCadex", "CommandPalette", "Editor", "Icons", "Menus", "Strings", "UILooks"],
            path: "features/markdown",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "MediaPreview",
            dependencies: ["CCadex", "CommandPalette", "Tabs", "Strings", "UILooks"],
            path: "features/media-preview",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "Preview",
            dependencies: ["CommandPalette", "Icons", "Menus", "Tabs", "Strings", "TempImages", "UILooks"],
            path: "features/preview",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))]
        ),
        .target(
            name: "Projects",
            dependencies: ["CommandPalette", "Tabs", "Icons", "Menus", "Strings", "StateGlyph", "UILooks", "Customize"],
            path: "features/projects",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "GitHistory",
            dependencies: ["CCadex", "CommandPalette", "Icons", "Menus", "Tabs", "Strings", "UILooks"],
            path: "features/git-history",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .target(
            name: "SourceControl",
            dependencies: ["CCadex", "CommandPalette", "Icons", "Menus", "Editor", "Tabs", "Strings", "UILooks"],
            path: "features/source-control",
            exclude: ["CLAUDE.md", "tests"],
            swiftSettings: [.unsafeFlags(["-enable-testing"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        // Tests are an executable: see shared/checks/Checks.swift.
        .target(name: "Checks", path: "shared/checks"),
        .executableTarget(
            name: "TerminalTests",
            dependencies: ["Terminal", "Checks"],
            path: "features/terminal/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),

        .executableTarget(
            name: "CommandPaletteTests",
            dependencies: ["CommandPalette", "Checks", "Icons"],
            path: "features/command-palette/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        // Shortcuts tests check the defaults of every feature's commands.
        .executableTarget(
            name: "ShortcutsTests",
            dependencies: ["Shortcuts", "CommandPalette", "Terminal", "Tabs", "Explorer", "Search", "Editor", "Markdown", "MediaPreview", "Preview", "SourceControl", "GitHistory", "Projects", "Checks"],
            path: "features/shortcuts/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),

        .executableTarget(
            name: "TabsTests",
            dependencies: ["Tabs", "Terminal", "Icons", "StateGlyph", "UILooks", "Checks"],
            path: "features/tabs/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),

        .executableTarget(
            name: "SSHTests",
            dependencies: ["SSH", "Checks"],
            path: "features/ssh/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "AgentsTests",
            dependencies: ["Agents", "Icons", "Menus", "SessionKit", "UILooks", "Checks"],
            path: "features/agents/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "CustomizeTests",
            dependencies: ["Customize", "Checks"],
            path: "shared/customize/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "HomeTests",
            dependencies: ["Home", "Checks"],
            path: "features/home/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "InspectorTests",
            dependencies: ["Inspector", "Checks"],
            path: "features/inspector/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "SidebarTests",
            dependencies: ["Sidebar", "Icons", "Menus", "StateGlyph", "UILooks", "Checks"],
            path: "features/sidebar/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "StatusBarTests",
            dependencies: ["UILooks", "StatusBar", "Checks", "Menus"],
            path: "features/status-bar/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "SettingsTests",
            dependencies: ["Settings", "Customize", "Checks"],
            path: "features/settings/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "ThemesTests",
            dependencies: ["Themes", "Checks"],
            path: "features/themes/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "ExplorerTests",
            dependencies: ["Explorer", "Icons", "CCadex", "Checks"],
            path: "features/explorer/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "SearchTests",
            dependencies: ["Search", "Explorer", "CommandPalette", "CCadex", "Checks"],
            path: "features/search/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "EditorTests",
            dependencies: ["Editor", "Explorer", "CCadex", "Checks"],
            path: "features/editor/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "MarkdownTests",
            dependencies: ["Markdown", "Editor", "Explorer", "CommandPalette", "Checks"],
            path: "features/markdown/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "MediaPreviewTests",
            dependencies: ["MediaPreview", "Explorer", "Checks"],
            path: "features/media-preview/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "PreviewTests",
            dependencies: ["Preview", "Checks"],
            path: "features/preview/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "ProjectsTests",
            dependencies: ["Projects", "Tabs", "Checks"],
            path: "features/projects/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "GitHistoryTests",
            dependencies: ["GitHistory", "Explorer", "Checks"],
            path: "features/git-history/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "ReviewTests",
            dependencies: ["Review", "Checks", "CommandPalette"],
            path: "features/review/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "SourceControlTests",
            dependencies: ["SourceControl", "Explorer", "CommandPalette", "Checks"],
            path: "features/source-control/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "ComputerUseTests",
            dependencies: ["ComputerUse", "Checks", "CommandPalette"],
            path: "features/computer-use/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "PowerTests",
            dependencies: ["Power", "Checks", "CommandPalette"],
            path: "features/power/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "UpdatesTests",
            dependencies: ["Updates", "Checks"],
            path: "features/updates/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "StringsTests",
            dependencies: ["Strings", "Checks"],
            path: "shared/strings/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(name: "MenusTests", dependencies: ["Menus", "Checks"], path: "shared/menus/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "UILooksTests", dependencies: ["UILooks", "Checks"], path: "shared/looks/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "StateGlyphTests", dependencies: ["StateGlyph", "UILooks", "Checks"], path: "shared/state-glyph/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "IconsTests", dependencies: ["Icons", "Checks"], path: "shared/icons/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(
            name: "WorktreesTests",
            dependencies: ["Worktrees", "CCadex", "Checks"],
            path: "features/worktrees/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "AgentToolsTests",
            dependencies: ["AgentTools", "SessionKit", "Checks"],
            path: "features/agent-tools/tests",
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
        .executableTarget(
            name: "TextIndexTests",
            dependencies: ["TextIndex", "Checks"],
            path: "shared/text-index/tests"
        ),
        .executableTarget(name: "MemoryTests", dependencies: ["Memory", "SessionKit", "Checks", "UILooks"], path: "features/memory/tests", exclude: ["fixtures"],
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "MachinesTests", dependencies: ["Machines", "Checks"], path: "features/machines/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "WebTests", dependencies: ["Web", "Checks", "CommandPalette"], path: "features/web/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "BotsTests", dependencies: ["Bots", "StateGlyph", "Strings", "UILooks", "Checks"], path: "features/bots/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "OrchestrationTests", dependencies: ["Orchestration", "SessionKit", "StateGlyph", "UILooks", "Checks"], path: "features/orchestration/tests",
                          linkerSettings: [.unsafeFlags(["-L", coreLibDir])]),
        .executableTarget(name: "SessionKitTests", dependencies: ["SessionKit", "Checks"], path: "shared/session-kit/tests"),
        .executableTarget(name: "TempImagesTests", dependencies: ["TempImages", "Checks"], path: "shared/temp-images/tests"),

        .executableTarget(
            name: "Cadex",
            dependencies: ["Terminal", "CommandPalette", "Shortcuts", "Tabs", "Themes", "StatusBar", "Sidebar", "Inspector", "Home", "Customize", "Agents", "AgentTools", "ComputerUse", "Memory", "Review", "SessionKit", "Worktrees", "SSH", "Machines", "Web", "Bots", "Orchestration", "Icons", "Settings", "Explorer", "Search", "Editor", "Markdown", "MediaPreview", "Preview", "SourceControl", "GitHistory", "Projects", "Menus", "Power", "Strings", "Updates", "UILooks"],
            path: "app",
            exclude: ["CLAUDE.md"],
            linkerSettings: [.unsafeFlags(["-L", coreLibDir])]
        ),
    ]
)
