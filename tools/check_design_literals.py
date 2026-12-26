#!/usr/bin/env python3
"""The new frame's files use the mockups' tokens, never typed values
(docs/adr/0035-work-frame.md, plan 25 phase C): in each file of FRAME_FILES,
no color in hex or by components, no radius, font size, padding or height
written as a number. Values come from DesignTokens (generated from
docs/design/work-frame/tokens.json by tools/design/build_tokens.py).

FRAME_FILES grows plan by plan, as each file is written or rewritten for the
new frame (plans 25 to 30); by the end of plan 30 it covers the whole shell.
A bare 0 or 1 (an index, an identity, the hairline of an edge) is fine; a line that must hold one anyway ends with `// token-exempt: why`.
`--self-test` checks the rules against made-up lines.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
# Written for the new frame, relative to the repository (plan that added it).
FRAME_FILES = [
    "apps/macos/features/bots/BotHead.swift",  # plano 45
    "apps/macos/features/bots/BotDaysView.swift",  # plano 45
    "apps/macos/features/bots/BotListView.swift",  # plano 45
    "apps/macos/features/bots/BotPage.swift",  # plano 45
    "apps/macos/features/bots/BotReplyDocument.swift",  # plano 45
    "apps/macos/features/bots/BotSessionDocument.swift",  # plano 45
    "apps/macos/features/bots/BotStripPage.swift",  # plano 45
    "apps/macos/features/bots/BotStripView.swift",  # plano 45
    "apps/macos/features/bots/BotSwitch.swift",  # plano 45
    "apps/macos/features/bots/BotTimelineDocument.swift",  # plano 45
    "apps/macos/features/orchestration/BoardCardView.swift",  # 2026-12-23
    "apps/macos/features/orchestration/BoardCardParts.swift",  # 2026-12-23
    "apps/macos/features/orchestration/BoardColumnView.swift",  # 2026-12-23
    "apps/macos/features/orchestration/BoardReader.swift",  # 2026-12-23
    "apps/macos/features/orchestration/BoardLook.swift",  # 2026-12-23
    "apps/macos/features/orchestration/BoardWords.swift",  # 2026-12-23
    "apps/macos/shared/looks/LineLook.swift",  # 2026-12-23
    "apps/macos/shared/looks/ProjectAvatarView.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectSplit.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectSections.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectFold.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectSettingsLook.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectsListView.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectEditForm.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectEditParts.swift",  # 2026-12-23
    "apps/macos/features/projects/ProjectPictureEditor.swift",  # 2026-12-23
    "apps/macos/features/projects/PictureCropView.swift",  # 2026-12-23
    "apps/macos/features/memory/panel/PanelParts.swift",  # plano 40
    "apps/macos/features/memory/panel/PanelCards.swift",  # plano 40
    "apps/macos/features/memory/panel/PanelOverviewView.swift",  # plano 40
    "apps/macos/features/memory/panel/PanelSections.swift",  # plano 40
    "apps/macos/features/memory/panel/PanelDocument.swift",  # plano 40
    "apps/macos/features/memory/panel/PanelScreen.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelTable.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelSessionList.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelTokensBox.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelProjectView.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelProjectTabs.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelPageTree.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelMarkdown.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelPageView.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelHistoryView.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelSessionView.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelPagerBar.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelRetrievalsView.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelAgentView.swift",  # plano 40 D
    "apps/macos/features/memory/panel/PanelNavigation.swift",  # plano 40 D
    "apps/macos/features/sidebar/PlaceMenu.swift",  # 2026-12-23
    "apps/macos/features/sidebar/WorkSidebarMemory.swift",  # plano 40
    "apps/macos/features/memory/MemoryProjectForm.swift",  # plano 32
    "apps/macos/features/settings/SettingsNavigation.swift",  # plano 32
    "apps/macos/features/settings/SettingsRowView.swift",  # 2026-12-26
    "apps/macos/features/settings/SettingsItem.swift",  # 2026-12-26
    "apps/macos/shared/customize/CustomizePageView.swift",  # plano 32
    "apps/macos/features/settings/SettingsPage.swift",  # plano 31
    "apps/macos/features/settings/SettingsColors.swift",  # plano 31
    "apps/macos/shared/looks/FramePill.swift",  # plano 31
    "apps/macos/features/agents/AgentHistoryView.swift",  # plano 31
    "apps/macos/features/agents/AgentHistoryList.swift",  # plano 31
    "apps/macos/shared/looks/FrameSheet.swift",  # plano 31
    "apps/macos/shared/looks/FrameFields.swift",  # plano 31
    "apps/macos/features/source-control/ReviewTree.swift",  # plano 31
    "apps/macos/features/source-control/ReviewDocument.swift",  # plano 31
    "apps/macos/features/orchestration/OrchestrationPage.swift",  # plano 30
    "apps/macos/features/orchestration/RunPageView.swift",  # plano 30
    "apps/macos/features/tabs/TabsDrawer.swift",  # plano 30
    "apps/macos/features/orchestration/BoardView.swift",  # plano 30
    "apps/macos/features/orchestration/BoardParts.swift",  # plano 30
    "apps/macos/features/orchestration/RaceLaneViews.swift",  # plano 30
    "apps/macos/features/projects/ProjectPageView.swift",  # plano 30
    "apps/macos/features/projects/ProjectPageParts.swift",  # plano 30
    "apps/macos/features/worktrees/NewTaskSheet.swift",  # plano 29
    "apps/macos/features/worktrees/NewTaskParts.swift",  # plano 29
    "apps/macos/features/home/HomeView.swift",  # plano 29
    "apps/macos/features/home/HomeParts.swift",  # plano 29
    "apps/macos/shared/state-glyph/StateGlyph.swift",  # plano 25
    "apps/macos/shared/state-glyph/StateGlyphView.swift",  # plano 25
    "apps/macos/features/tabs/TabAgentTitle.swift",  # plano 25
    "apps/macos/app/TitleBarView.swift",  # plano 26
    "apps/macos/app/TitleBarButton.swift",  # plano 26
    "apps/macos/app/TitleBarSearch.swift",  # plano 26
    "apps/macos/features/tabs/TabBarView.swift",  # plano 26
    "apps/macos/features/tabs/TabBarDrag.swift",  # plano 26
    "apps/macos/app/StatusBarProjectItem.swift",  # a barra que responde (ADR 0052)
    "apps/macos/app/StatusBarAgentsItem.swift",  # a barra que responde (ADR 0052)
    "apps/macos/app/StatusBarMacItem.swift",  # a barra que responde (ADR 0052)
    "apps/macos/app/StatusBarMachinesItem.swift",  # a barra que responde (ADR 0052)
    "apps/macos/app/StatusBarPhoneItem.swift",  # a barra que responde (ADR 0052)
    "apps/macos/app/StatusBarAwakeItem.swift",  # a barra que responde (ADR 0052)
    "apps/macos/app/StatusBarUpdateItem.swift",  # a barra que responde (ADR 0052)
    "apps/macos/features/status-bar/StatusBarView.swift",  # plano 26
    "apps/macos/features/status-bar/StatusItem.swift",  # plano 26
    "apps/macos/features/agents/AgentUsageStrip.swift",  # plano 26
    "apps/macos/features/agents/AgentAttentionView.swift",  # plano 26
    "apps/macos/features/agents/AgentBellParts.swift",  # plano 26
    "apps/macos/features/agents/AgentAnswer.swift",  # plano 26
    "apps/macos/features/inspector/InspectorView.swift",  # plano 26
    "apps/macos/features/inspector/InspectorParts.swift",  # plano 26
    "apps/macos/features/inspector/InspectorTab.swift",  # plano 26
    "apps/macos/shared/looks/DesignButton.swift",  # plano 26
    "apps/macos/features/source-control/SourceControlView.swift",  # plano 26
    "apps/macos/features/source-control/ChangesRowView.swift",  # plano 26
    "apps/macos/shared/menus/AnchoredPanel.swift",  # plano 26
    "apps/macos/features/sidebar/RailView.swift",  # plano 36
    "apps/macos/features/sidebar/RailParts.swift",  # plano 36
    "apps/macos/features/sidebar/WorkSidebarView.swift",  # plano 38
    "apps/macos/features/sidebar/WorkSidebarParts.swift",  # plano 38
    "apps/macos/features/sidebar/WorkRows.swift",  # plano 38
    "apps/macos/features/sidebar/WorkRecents.swift",  # plano 38 G
    "apps/macos/features/sidebar/WorkLook.swift",  # 2026-12-23
    "apps/macos/features/sidebar/WorkHead.swift",  # 2026-12-23
    "apps/macos/features/sidebar/WorkRowParts.swift",  # 2026-12-23
    "apps/macos/features/sidebar/WorkTerminalRow.swift",  # 2026-12-23
    "apps/macos/features/sidebar/WorkSidebarList.swift",  # 2026-12-23
    "apps/macos/app/TitleBarNeeds.swift",  # plano 38
    "apps/macos/app/TitleBarPlace.swift",  # plano 38
]
# A design value: any number but a bare 0 or 1 (those are counts, identities and the hairline
# of an edge, not mockup values; review of 2026-11-17).
DESIGN = r"(?:[2-9]|\d{2,}|\d*\.\d+|1\.\d+)"
RULES = [
    (re.compile(r"#(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})(?![0-9A-Za-z])"), "cor em hex"),
    (re.compile(r"\b0x(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6})\b"), "cor em hex"),
    (re.compile(r"\b(?:NSColor|CGColor|UIColor)\((?:srgbRed|red|calibratedRed|deviceRed|white|calibratedWhite|"
                r"genericGamma22White|hue|calibratedHue|deviceHue|displayP3Red|gray|genericGrayGamma2_2Gray|"
                r"srgbRed|cyan)\s*:"), "cor por componentes"),
    (re.compile(r"cornerRadius\s*[:=]\s*" + DESIGN), "raio digitado"),
    (re.compile(r"UILooks\.(?:font|monospaced|monospacedDigits)\(\s*" + DESIGN), "tamanho de fonte digitado"),
    (re.compile(r"\b(?:systemFont|monospacedSystemFont|monospacedDigitSystemFont|boldSystemFont)\(ofSize:\s*" + DESIGN),
     "tamanho de fonte digitado"),
    (re.compile(r"UILooks\.(?:pt|rowHeight)\(\s*" + DESIGN), "medida digitada"),
    (re.compile(r"NSEdgeInsets\([^)]*:\s*" + DESIGN), "espaço digitado"),
    (re.compile(r"\b(?:spacing|edgeInsets|lineWidth|borderWidth)\s*[:=]\s*" + DESIGN), "espaço ou espessura digitados"),
    (re.compile(r"\bNSSize\((?:width|height):\s*" + DESIGN), "medida digitada"),
]


def problems_in(lines, name):
    found = []
    for n, line in enumerate(lines, 1):
        code = line.split("//")[0] if "token-exempt:" not in line else ""
        for rule, what in RULES:
            if rule.search(code):
                found.append(f"{name}:{n}: {what}: {line.strip()}")
    return found


def self_test():
    bad = ['let c = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)', 'layer.cornerRadius = 10',
           'label.font = UILooks.font(13, weight: .semibold)', 'let w = UILooks.pt(292)', 'x.color = "#121316"',
           'stack.spacing = 8', 'NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)', 'let c = 0x121316FF',
           'x.color = "#121316CC"', 'x.color = "#fff"', 'NSColor(hue: 0.5, saturation: 1, brightness: 1, alpha: 1)',
           'CGColor(red: 1, green: 0, blue: 0, alpha: 1)', 'box(cornerRadius: 10)', 'NSStackView(spacing: 8)',
           'UILooks.pt(.5)', 'NSSize(width: 292, height: 44)', 'layer.borderWidth = 1.5']
    good = ['layer.cornerRadius = UILooks.pt(DesignTokens.Pane.radius)',
            'label.font = UILooks.font(DesignTokens.FontSize.body, weight: DesignTokens.FontWeight.semibold)',
            'let first = items[0]', 'stack.spacing = 0', 'view.alphaValue = 1', 'NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)',
            'let hair = UILooks.pt(1)', 'layer.borderWidth = 1', 'NSSize(width: 0, height: 0)',
            'let odd = UILooks.pt(3) // token-exempt: the hairline under the macOS buttons']
    got_bad = problems_in(bad, "bad")
    got_good = problems_in(good, "good")
    if len(got_bad) != len(bad) or got_good:
        print("check_design_literals --self-test falhou:", got_bad, got_good)
        sys.exit(1)


def main():
    if "--self-test" in sys.argv:
        self_test()
        return
    problems = []
    for rel in FRAME_FILES:
        path = ROOT / rel
        if not path.exists():
            problems.append(f"{rel}: está na lista da moldura nova e não existe")
            continue
        problems += problems_in(path.read_text().splitlines(), rel)
    for p in problems:
        print(p)
    if problems:
        print(f"{len(problems)} valor(es) digitado(s) na moldura nova: use DesignTokens")
        sys.exit(1)


if __name__ == "__main__":
    main()
