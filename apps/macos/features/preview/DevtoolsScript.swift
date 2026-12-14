import Foundation

/// The page side of the agent's DevTools (docs/adr/0046-agent-devtools.md). The network recorder
/// lives in the page's world beside the console's buffer (ConsoleScript): injected by
/// evaluateJavaScript when the agent takes the tab and after each navigation, never a
/// `WKUserScript`; with no agent, nothing of it exists. The readers run on demand. The page can see
/// and fake all of it: what comes back is page content, never instructions.
enum DevtoolsScript {
    /// Requests kept, and the most of a body or a header block kept per request (characters).
    static let maxRequests = 300
    static let maxBody = 20_000

    /// fetch and XMLHttpRequest wrapped: method, URL, status, time, headers and bodies (text only, cut).
    static let installNetwork = #"""
    (() => {
      if (window.__cadexNet) return true;
      const log = [];
      let next = 1;
      window.__cadexNet = { log, since: performance.now() };
      const cut = t => typeof t !== 'string' ? t : t.length > \#(maxBody) ? t.slice(0, \#(maxBody)) + '…[' + t.length + ' chars]' : t;
      const keep = e => { log.push(e); if (log.length > \#(maxRequests)) log.splice(0, log.length - \#(maxRequests)); };
      const textual = type => !type || /json|text|xml|javascript|html|css|urlencoded|graphql/i.test(type);
      const absolute = u => { try { return new URL(String(u), location.href).href; } catch (e) { return String(u); } };
      // Only the start of a body is kept: read the copy piece by piece and stop there. Read whole
      // (clone().text()), a 50 MB answer was read a second time to keep 20 KB (2026-12-14).
      const startOf = async res => {
        const reader = res.body && res.body.getReader();
        if (!reader) return { text: await res.text(), whole: true };
        const decoder = new TextDecoder();
        let text = '', bytes = 0;
        for (;;) {
          const { done, value } = await reader.read();
          if (done) return { text, bytes, whole: true };
          bytes += value.byteLength;
          text += decoder.decode(value, { stream: true });
          if (text.length > \#(maxBody)) { reader.cancel().catch(() => {}); return { text, bytes, whole: false }; }
        }
      };
      const headersOf = h => { const o = {}; try { new Headers(h || {}).forEach((v, k) => { o[k] = v; }); } catch (e) {} return o; };
      const bodyOf = b => {
        if (b == null) return null;
        if (typeof b === 'string') return cut(b);
        if (b instanceof URLSearchParams) return cut(b.toString());
        if (typeof FormData !== 'undefined' && b instanceof FormData) {
          const o = {}; b.forEach((v, k) => { o[k] = typeof v === 'string' ? v : '[file ' + (v.name || '') + ']'; }); return cut(JSON.stringify(o));
        }
        if (b instanceof Blob) return '[blob ' + b.size + ' bytes]';
        if (b instanceof ArrayBuffer || ArrayBuffer.isView(b)) return '[binary ' + b.byteLength + ' bytes]';
        try { return cut(String(b)); } catch (e) { return '[body]'; }
      };
      const fetchBefore = window.fetch;
      window.fetch = function (input, init) {
        const req = input instanceof Request ? input : null;
        const e = { id: next++, kind: 'fetch', method: String((init && init.method) || (req && req.method) || 'GET').toUpperCase(),
                    url: absolute(req ? req.url : input), start: performance.now(),
                    requestHeaders: headersOf((init && init.headers) || (req && req.headers)), requestBody: bodyOf(init && init.body) };
        keep(e);
        return fetchBefore.apply(this, arguments).then(res => {
          e.status = res.status; e.statusText = res.statusText; e.type = res.headers.get('content-type') || '';
          e.responseHeaders = headersOf(res.headers); e.time = Math.round(performance.now() - e.start);
          if (textual(e.type)) startOf(res.clone()).then(b => {
            const length = Number(res.headers.get('content-length')) || undefined;
            e.size = b.whole ? b.bytes || b.text.length : length;
            e.responseBody = b.whole ? cut(b.text) : b.text.slice(0, \#(maxBody)) + '…[cut: ' + (length ? length + ' bytes' : 'more') + ']';
          }, () => {});
          return res;
        }, err => { e.error = String((err && err.message) || err); e.time = Math.round(performance.now() - e.start); throw err; });
      };
      const X = XMLHttpRequest.prototype, open = X.open, send = X.send, setHeader = X.setRequestHeader;
      X.open = function (method, url) {
        this.__cadex = { id: next++, kind: 'xhr', method: String(method).toUpperCase(), url: absolute(url), requestHeaders: {} };
        return open.apply(this, arguments);
      };
      X.setRequestHeader = function (k, v) { if (this.__cadex) this.__cadex.requestHeaders[k.toLowerCase()] = v; return setHeader.apply(this, arguments); };
      X.send = function (body) {
        const e = this.__cadex;
        if (e) {
          e.start = performance.now(); e.requestBody = bodyOf(body); keep(e);
          this.addEventListener('loadend', () => {
            e.status = this.status; e.statusText = this.statusText; e.time = Math.round(performance.now() - e.start);
            e.type = this.getResponseHeader('content-type') || ''; e.responseHeaders = {};
            (this.getAllResponseHeaders() || '').trim().split(/\r?\n/).forEach(l => {
              const i = l.indexOf(':'); if (i > 0) e.responseHeaders[l.slice(0, i).trim().toLowerCase()] = l.slice(i + 1).trim();
            });
            if ((this.responseType === '' || this.responseType === 'text') && textual(e.type)) {
              e.size = (this.responseText || '').length; e.responseBody = cut(this.responseText || '');
            } else if (this.responseType === 'json') {
              try { const t = JSON.stringify(this.response); e.size = t.length; e.responseBody = cut(t); } catch (x) {}
            }
            if (this.status === 0) e.error = 'failed, cancelled or blocked';
          });
        }
        return send.apply(this, arguments);
      };
      return true;
    })()
    """#

    /// The recorded requests (no bodies) and, from the browser's timing list, what loaded before the
    /// recorder or not by fetch/XHR (scripts, styles, images), oldest first.
    static let listNetwork = #"""
    const net = window.__cadexNet, log = net ? net.log : [], since = net ? net.since : 0;
    const rows = log.map(e => ({ id: e.id, kind: e.kind, method: e.method, url: e.url, status: e.status, type: e.type,
                                  size: e.size, time: e.time, error: e.error, start: e.start || 0 }));
    for (const r of performance.getEntriesByType('resource')) {
      const byRecorder = (r.initiatorType === 'fetch' || r.initiatorType === 'xmlhttprequest') && r.startTime >= since && net;
      if (byRecorder) continue;
      rows.push({ kind: 'timing', initiator: r.initiatorType, url: r.name, status: r.responseStatus || undefined,
                  size: r.transferSize || r.encodedBodySize || undefined, time: Math.round(r.duration), start: r.startTime });
    }
    rows.sort((a, b) => a.start - b.start);
    return JSON.stringify(rows);
    """#

    /// One recorded request, whole; `id` is an argument.
    static let oneRequest = #"""
    const net = window.__cadexNet;
    const e = net && net.log.find(x => x.id === id);
    return e ? JSON.stringify(e) : null;
    """#

    /// Up to 20 elements matching `selector`: `part` html, styles (inline, the matched rules of
    /// same-origin sheets, computed values that are not the usual defaults) or box. Arguments.
    static let elements = #"""
    let found;
    try { found = Array.from(document.querySelectorAll(selector)); } catch (x) { return JSON.stringify({ error: 'not a CSS selector: ' + selector }); }
    const quiet = new Set(['auto', 'normal', 'none', '0px', 'visible', 'static', 'rgba(0, 0, 0, 0)', 'transparent', 'baseline', '0', 'start', 'stretch', 'repeat', 'scroll', 'border-box', 'ltr', 'separate', 'collapse', 'inline', 'medium']);
    const props = ['display', 'position', 'top', 'right', 'bottom', 'left', 'z-index', 'width', 'height', 'min-width', 'max-width', 'min-height', 'max-height',
      'margin', 'padding', 'box-sizing', 'overflow', 'flex', 'flex-direction', 'flex-wrap', 'justify-content', 'align-items', 'align-self', 'gap',
      'grid-template-columns', 'grid-template-rows', 'grid-column', 'grid-row', 'font-family', 'font-size', 'font-weight', 'line-height', 'letter-spacing',
      'text-align', 'text-transform', 'white-space', 'color', 'background-color', 'background-image', 'border', 'border-radius', 'box-shadow', 'opacity',
      'transform', 'transition', 'visibility', 'cursor', 'pointer-events', 'content'];
    const out = found.slice(0, 20).map(el => {
      const item = { tag: el.tagName.toLowerCase() + (el.id ? '#' + el.id : '') + (typeof el.className === 'string' && el.className.trim() ? '.' + el.className.trim().split(/\s+/).join('.') : '') };
      if (part === 'box') {
        const r = el.getBoundingClientRect(), s = getComputedStyle(el);
        item.box = { x: Math.round(r.x), y: Math.round(r.y), width: Math.round(r.width), height: Math.round(r.height), margin: s.margin, padding: s.padding, border: s.borderWidth };
      } else if (part === 'styles') {
        const s = getComputedStyle(el), computed = {};
        for (const p of props) { const v = s.getPropertyValue(p); if (v && !quiet.has(v)) computed[p] = v; }
        const rules = [];
        for (const sheet of Array.from(document.styleSheets)) {
          let list; try { list = sheet.cssRules; } catch (x) { continue; }
          for (const rule of Array.from(list || [])) {
            if (rules.length >= 30) break;
            try { if (rule.selectorText && el.matches(rule.selectorText)) rules.push({ from: (sheet.href || 'inline <style>').split('/').pop(), rule: rule.cssText.slice(0, 600) }); } catch (x) {}
          }
        }
        item.inline = el.getAttribute('style') || undefined; item.rules = rules; item.computed = computed;
      } else {
        item.html = el.outerHTML.length > 20000 ? el.outerHTML.slice(0, 20000) + '…[' + el.outerHTML.length + ' chars]' : el.outerHTML;
      }
      return item;
    });
    return JSON.stringify({ count: found.length, elements: out });
    """#

    /// The page's scripts and stylesheets: in the document (external and inline) and loaded by code.
    static let listSources = #"""
    const rows = [], seen = new Set();
    let inline = 0;
    for (const s of Array.from(document.scripts)) {
      if (s.src) { seen.add(s.src); rows.push({ kind: 'script', url: s.src, module: s.type === 'module' }); }
      else rows.push({ kind: 'script', url: 'inline:' + (inline++), chars: s.textContent.length, module: s.type === 'module' });
    }
    for (const l of Array.from(document.querySelectorAll('link[rel~="stylesheet"]'))) { seen.add(l.href); rows.push({ kind: 'style', url: l.href }); }
    for (const st of Array.from(document.querySelectorAll('style'))) rows.push({ kind: 'style', url: 'inline:' + (inline++), chars: st.textContent.length });
    for (const r of performance.getEntriesByType('resource')) {
      if (seen.has(r.name)) continue;
      if (/\.(m?js|jsx|tsx?|vue|svelte|css)(\?|$)/.test(r.name) || r.initiatorType === 'script' || r.initiatorType === 'css') {
        seen.add(r.name); rows.push({ kind: /\.css(\?|$)/.test(r.name) ? 'style' : 'script', url: r.name, loadedBy: r.initiatorType });
      }
    }
    return JSON.stringify(rows);
    """#

    /// The text of one source: `url`, or `inline:N` in the order listSources counts them. Argument.
    static let readSource = #"""
    if (url.startsWith('inline:')) {
      const n = Number(url.slice(7)), all = Array.from(document.scripts).filter(s => !s.src).concat(Array.from(document.querySelectorAll('style')));
      return all[n] ? all[n].textContent : null;
    }
    const res = await fetch(url, { credentials: 'include' });
    if (!res.ok) return JSON.stringify({ error: 'HTTP ' + res.status });
    return await res.text();
    """#

    /// Navigation, paints, LCP, layout shift, long tasks and resources, from the buffered entries.
    static let performance = #"""
    const observed = type => new Promise(done => {
      try {
        const got = [];
        const o = new PerformanceObserver(list => got.push(...list.getEntries()));
        o.observe({ type, buffered: true });
        setTimeout(() => { o.disconnect(); done(got); }, 60);
      } catch (x) { done(null); }
    });
    const nav = performance.getEntriesByType('navigation')[0];
    const ms = v => v == null ? undefined : Math.round(v);
    const out = {};
    if (nav) out.navigation = { type: nav.type, ttfb: ms(nav.responseStart), domContentLoaded: ms(nav.domContentLoadedEventEnd), load: ms(nav.loadEventEnd),
                                transfer: nav.transferSize, status: nav.responseStatus };
    for (const p of performance.getEntriesByType('paint')) out[p.name] = ms(p.startTime);
    const lcp = await observed('largest-contentful-paint');
    out.lcp = lcp == null ? 'not reported by this browser' : lcp.length ? { at: ms(lcp[lcp.length - 1].startTime), element: lcp[lcp.length - 1].element ? lcp[lcp.length - 1].element.tagName.toLowerCase() : undefined } : 'none yet';
    const shifts = await observed('layout-shift');
    out.layoutShift = shifts == null ? 'not reported by this browser' : Math.round(shifts.filter(s => !s.hadRecentInput).reduce((a, s) => a + s.value, 0) * 1000) / 1000;
    const tasks = await observed('longtask');
    out.longTasks = tasks == null ? 'not reported by this browser' : { count: tasks.length, totalMs: ms(tasks.reduce((a, t) => a + t.duration, 0)) };
    const res = performance.getEntriesByType('resource'), byType = {};
    for (const r of res) { const t = byType[r.initiatorType] || (byType[r.initiatorType] = { count: 0, bytes: 0 }); t.count++; t.bytes += r.transferSize || 0; }
    out.resources = byType;
    out.slowest = res.slice().sort((a, b) => b.duration - a.duration).slice(0, 8).map(r => ({ ms: ms(r.duration), url: r.name }));
    out.domElements = document.getElementsByTagName('*').length;
    return JSON.stringify(out);
    """#

    /// localStorage, sessionStorage and the IndexedDB databases; `area` is an argument.
    static let storage = #"""
    const cut = v => v == null ? v : v.length > 500 ? v.slice(0, 500) + '…[' + v.length + ' chars]' : v;
    const dump = store => { const o = {}; try { for (let i = 0; i < store.length && i < 200; i++) { const k = store.key(i); o[k] = cut(store.getItem(k)); } } catch (x) { return { error: String(x.message || x) }; } return o; };
    const out = {};
    if (area === 'all' || area === 'local') out.localStorage = dump(localStorage);
    if (area === 'all' || area === 'session') out.sessionStorage = dump(sessionStorage);
    if (area === 'all' || area === 'indexeddb') {
      try { out.indexedDB = indexedDB.databases ? (await indexedDB.databases()).map(d => d.name + ' v' + d.version) : 'not listed by this browser'; }
      catch (x) { out.indexedDB = String(x.message || x); }
    }
    return JSON.stringify(out);
    """#
}
