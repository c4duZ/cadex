import Foundation
import JavaScriptCore

/// browser_eval's code as the body WebKit runs in the page's world (docs/adr/0046-agent-devtools.md).
/// An expression comes back as its value; statements need `return`, as in a function. Which one it
/// is gets decided by parsing alone, never by running it once to see: run twice, a POST in the
/// code would go twice. Parsed by the system's JavaScriptCore, which runs nothing.
enum DevtoolsEval {
    /// At most this much text comes back.
    static let maxText = 20_000

    /// The body for callAsyncJavaScript: the code in an async function, its value shown as text.
    static func body(for code: String) -> String {
        let inner = isExpression(code) ? "return (\n\(expression(code))\n);" : code
        return "const __value = await (async () => {\n\(inner)\n})();\nreturn (\(show))(__value);"
    }

    /// Whether `code` parses as one expression (`1 + 1`, `document.title`, `await fetch(...)`).
    static func isExpression(_ code: String) -> Bool {
        let trimmed = expression(code)
        return !trimmed.isEmpty && parses("(async () => (\n\(trimmed)\n))")
    }

    /// The code without its spaces around and one closing ";" (`document.title;` is an expression).
    private static func expression(_ code: String) -> String {
        var trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix(";") { trimmed.removeLast() }
        return trimmed
    }

    /// Whether `source` is valid JavaScript, checked without running it.
    static func parses(_ source: String) -> Bool {
        guard let context = JSGlobalContextCreate(nil) else { return false }
        defer { JSGlobalContextRelease(context) }
        let script = JSStringCreateWithCFString(source as CFString)
        defer { JSStringRelease(script) }
        return JSCheckScriptSyntax(context, script, nil, 0, nil)
    }

    /// The value as the console shows it: text as is, elements by their HTML's start, functions by
    /// their name, errors with their stack, the rest as JSON (cycles, Maps, Sets and BigInts said).
    static let show = #"""
    (value) => {
      const cut = t => t.length > \#(maxText) ? t.slice(0, \#(maxText)) + '…[' + t.length + ' chars]' : t;
      if (value === undefined) return 'undefined';
      if (typeof value === 'string') return cut(value);
      if (typeof value === 'function') return 'function ' + (value.name || '(anonymous)');
      if (value instanceof Error) return value.name + ': ' + value.message + (value.stack ? '\n' + value.stack : '');
      if (typeof Node !== 'undefined' && value instanceof Node) return cut(value.outerHTML || value.textContent || value.nodeName);
      const seen = new WeakSet();
      try {
        return cut(JSON.stringify(value, (k, v) => {
          if (typeof v === 'bigint') return v.toString() + 'n';
          if (typeof v === 'function') return '[function ' + (v.name || 'anonymous') + ']';
          if (typeof Node !== 'undefined' && v instanceof Node) return '[' + (v.nodeName || 'node').toLowerCase() + ']';
          if (v instanceof Map) return { '[Map]': Array.from(v.entries()) };
          if (v instanceof Set) return { '[Set]': Array.from(v.values()) };
          if (v && typeof v === 'object') { if (seen.has(v)) return '[circular]'; seen.add(v); }
          return v;
        }, 2) ?? String(value));
      } catch (x) { return cut(String(value)); }
    }
    """#
}
