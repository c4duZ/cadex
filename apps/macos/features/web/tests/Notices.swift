import Checks
import Foundation
import JavaScriptCore
@testable import Web

// A tap on the phone's notice always ends on its terminal (the owner, 2026-12-24). The page's own
// push.js and sw.js run here with the browser around them made up. Run with `make macos-test`.

/// push.js over a made-up page: `opened` is every terminal it went to.
@MainActor
private func noticePage() throws -> JSContext {
    let js = JSContext()!
    js.exceptionHandler = { _, error in print("js: \(error?.toString() ?? "?")") }
    js.evaluateScript("""
    var opened = [], toasts = [], heard = {}, written = null;
    var document = { visibilityState: "visible", addEventListener: (n, f) => heard[n] = f };
    var window = { addEventListener: (n, f) => heard[n] = f, caches: true };
    var caches = { open: async () => ({ match: async () => written && { json: async () => JSON.parse(written) } }),
                   delete: async () => { written = null; } };
    var navigator = { serviceWorker: { addEventListener: (n, f) => heard["sw"] = f } };
    var location = { search: "", hash: "", protocol: "https:" };
    var history = { state: null, replaceState: () => { location.search = ""; } };
    function URLSearchParams(text) { const all = Object.fromEntries(text.replace("?", "").split("&").map((p) => p.split("=")));
      this.get = (k) => all[k] || null; }
    var setTimeout = (f) => { f(); };
    var state = { home: null, live: false, view: "home" }, term = { id: null };
    function toast(t) { toasts.push(t); }
    function openTerminal(t) { term.id = t.id; state.view = "term"; opened.push(t.id); }
    function findTerminal(id) { return (state.home ? state.home.projects : []).flatMap((p) => p.terminals).find((t) => t.id === id) || null; }
    function home(list, fresh) { state.home = { projects: [{ name: "p", terminals: list }] }; state.live = true; return landNotice(fresh); }
    """)
    js.evaluateScript(try String(contentsOf: WebServer.findPage()!.appendingPathComponent("push.js"), encoding: .utf8)
        .replacingOccurrences(of: "\"use strict\";", with: ""))
    return js
}

@MainActor
private func opened(_ js: JSContext) -> String { js.evaluateScript("opened.join() + '|' + toasts.length")!.toString() }

@MainActor
let noticeChecks: [(name: String, body: Checks.Body)] = [
    ("a notice tapped with the page closed waits for the Mac's home, then opens its terminal once", {
        let js = try noticePage()
        js.evaluateScript("location.search = '?t=7&k=a&at=' + Date.now(); terminalFromNotice();")
        expect(opened(js) == "|0")
        js.evaluateScript("home([{ id: '7', kept: 'a' }], true); term.id = null; state.view = 'home'; home([{ id: '7', kept: 'a' }], true)")
        expect(opened(js) == "7|0", "not taken back there after leaving: \(opened(js))")
    }),
    ("the message lost: what the worker wrote down takes the page there when it comes into view", {
        let js = try noticePage()
        js.evaluateScript("terminalFromNotice(); home([{ id: '7' }, { id: '8' }], true); written = JSON.stringify({ terminal: '8', at: Date.now() }); heard.visibilitychange()")
        expect(opened(js) == "8|0", opened(js))
        // The message after it is the same tap; another tap is another.
        js.evaluateScript("heard.sw({ data: { type: 'open-terminal', notice: JSON.parse(written) } })")
        expect(opened(js) == "8|0", opened(js))
        js.evaluateScript("heard.sw({ data: { type: 'open-terminal', notice: { terminal: '7', at: Date.now() + 5 } } })")
        expect(opened(js) == "8,7|0", opened(js))
        expect(js.evaluateScript("written !== null")!.toBool(), "kept until the Mac's next home: a page loaded again still gets there")
        js.evaluateScript("home([{ id: '7' }, { id: '8' }], true)")
        expect(js.evaluateScript("written === null")!.toBool())
    }),
    ("Cadex opened again since the notice: the terminal by its lasting name, never another with its old id", {
        let js = try noticePage()
        js.evaluateScript("home([{ id: '7', kept: 'a' }], true); heard = {}; terminalFromNotice(); heard.sw({ data: { type: 'open-terminal', notice: { terminal: '7', kept: 'a', at: Date.now() } } })")
        js.evaluateScript("home([{ id: '7', kept: 'b' }, { id: '9', kept: 'a' }], true)")
        expect(opened(js).hasPrefix("7"), opened(js))
        let late = try noticePage()
        late.evaluateScript("terminalFromNotice(); openNotice({ terminal: '7', kept: 'a', at: Date.now() }); home([{ id: '7', kept: 'b' }, { id: '9', kept: 'a' }], true)")
        expect(opened(late) == "9|0", opened(late))
    }),
    ("a closed terminal says so, and an old notice is let go", {
        let js = try noticePage()
        js.evaluateScript("terminalFromNotice(); openNotice({ terminal: '7', at: Date.now() }); home([{ id: '8' }], true)")
        expect(opened(js) == "|1", opened(js))
        js.evaluateScript("openNotice({ terminal: '8', at: Date.now() - 200000 }); home([{ id: '8' }], true)")
        expect(opened(js) == "|1", opened(js))
    }),
    ("the worker: a tap is written down, told to the open page before and after it comes forward, a request like the rest", {
        let js = JSContext()!
        js.exceptionHandler = { _, error in expect(false, "\(error?.toString() ?? "?")") }
        js.evaluateScript("""
        var on = {}, told = [], put = null, address = null, focused = 0, fails = false;
        var page = { visibilityState: "hidden", postMessage: (m) => told.push(m), focus: async () => { if (fails) throw 1; focused++; } }, pages = [page];
        var self = { addEventListener: (n, f) => on[n] = f, location: {}, clients: { matchAll: async () => pages, openWindow: async (u) => { address = u; } } };
        function Response(body) { this.body = body; }
        var caches = { open: async () => ({ put: async (k, r) => { put = JSON.parse(r.body); } }) };
        function tap() { on.notificationclick({ notification: { close() {}, data: { terminal: "7", kept: "a" } }, waitUntil() {} }); }
        """)
        js.evaluateScript(try String(contentsOf: WebServer.findPage()!.appendingPathComponent("sw.js"), encoding: .utf8))
        js.evaluateScript("tap()")
        expect(js.evaluateScript("put.terminal === '7' && put.kept === 'a' && told.length === 2 && told[0].type === 'open-terminal' && told[0].notice.at === put.at && focused === 1 && address === null")!.toBool())
        js.evaluateScript("fails = true; tap()")
        expect(js.evaluateScript("address")!.toString().hasPrefix("/?t=7&k=a&at="), "a page that cannot come forward: a new one")
        js.evaluateScript("address = null; pages = []; tap()")
        expect(js.evaluateScript("address")!.toString().hasPrefix("/?t=7&k=a&at="))
    }),
]
