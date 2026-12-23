import Checks
import Foundation
@testable import Memory

// A memory page read for showing it rendered (plan 34 D and E): the body after the frontmatter as
// headings, paragraphs and items, and the tags in both forms.

func pageTextTests() -> [(name: String, body: Checks.Body)] { [
    ("a page's body: no frontmatter, no title heading, headings, joined paragraphs, items, marks as plain text", {
        let text = "---\ntitle: X\ntags:\n- ai-memory\n- cadex\n---\n# X\n\n## Contexto\n\nO usuário pediu\numa passada pelo `AI Memory`.\n\n- Apagadas **6** páginas\n- [handoff](a.md) escrito\n"
        let blocks = MemoryPageText.blocks(text)
        expect(blocks == [.heading("Contexto"), .paragraph("O usuário pediu uma passada pelo AI Memory."),
                          .item("Apagadas 6 páginas"), .item("handoff escrito")], "\(blocks)")
        expect(MemoryPageText.tags(text) == ["ai-memory", "cadex"])
    }),
    ("a page with no title in its frontmatter is called by its own heading; a link to a page reads as its words", {
        expect(MemoryPageText.title("---\nkind: rule\n---\n\n# Notas de `release`\n\ntexto") == "Notas de release")
        expect(MemoryPageText.title("---\nkind: rule\n---\ntexto\n# Depois") == nil)
        expect(MemoryPageText.plain("Ver [[gotchas/avatar-borrado]] e [[decisions/x|a decisão]].") == "Ver avatar-borrado e a decisão.")
    }),
    ("tags inline, and none without a frontmatter", {
        expect(MemoryPageText.tags("---\ntags: [a, \"b c\"]\n---\nbody") == ["a", "b c"])
        expect(MemoryPageText.tags("no frontmatter\ntags: [a]").isEmpty)
        expect(MemoryPageText.blocks("plain line") == [.paragraph("plain line")])
    }),
    ("the engine's own files are not pages: _meta, a month's log, the pending proposals", {
        func page(_ relative: String) -> MemoryPage { MemoryPage(path: "/w/" + relative, relative: relative, title: relative) }
        expect(page("_meta.md").isEngineFile && page("log-2026-11.md").isEngineFile && page("_pending/01a1.md").isEngineFile)
        expect(!page("_rules/no-migration.md").isEngineFile && !page("decisions/x.md").isEngineFile && !page("sessions/log-x.md").isEngineFile)
    }),
    ("a page knows its session from the engine's own source form, ai-memory://session/<id>", {
        let front = MemoryFrontmatter.parse("---\ntitle: X\nsources:\n- resource: ai-memory://session/4d9262aa-d4f4\n  author: process:claude-code\n---\n")
        expect(MemoryWiki.sessionID(front, relative: "decisions/x.md") == "4d9262aa-d4f4")
    }),
] }
