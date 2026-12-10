//
//  ConsoleForwarder.swift
//  MarkNote
//

import WebKit
import os

/// 在 Windows 上调试网页。
///
/// Windows 上没有 Safari 的网页检查器，看不到网页的 console。这里在页面加载前注入一段脚本，
/// 把 console.log / warn / error 和没接住的错误转给原生，写进系统日志，
/// 就能在 VS Code 里、或者 `kxbuild run --wait-logs` 的输出里和原生日志一起看到。只在 Debug 版本里装。
final class ConsoleForwarder: NSObject, WKScriptMessageHandler {
    static let name = "console"
    private static let log = Logger(subsystem: "so.phonegame.marknote", category: "网页")

    // #"""…"""#：原始字符串，里面的反斜杠原样交给 JavaScript（正则表达式要用）
    private static let script = #"""
    (function () {
      // 错误对象：名字、说明，再从调用栈里找出第一个有行号的位置，比如 app.js:165:9
      const where = error => {
        const found = /([^/\s]+):(\d+):\d+$/m.exec(error.stack || '');
        return found ? `（${found[1]} 第 ${found[2]} 行）` : '';
      };
      const text = value => value instanceof Error ? `${value.name}: ${value.message}${where(value)}`
        : typeof value === 'string' ? value : JSON.stringify(value);
      const send = (level, values) =>
        window.webkit.messageHandlers.console.postMessage({ level, text: values.map(text).join(' ') });
      for (const level of ['log', 'info', 'warn', 'error']) {
        const original = console[level];
        console[level] = function (...values) { send(level, values); original.apply(console, values); };
      }
      // 没人接住的错误。页面从 file:// 加载，别的文件里抛出的错误在这里只剩一句 Script error.，
      // 所以 app.js 用 safe() 包住按钮的处理函数，在 catch 里 console.error(error)，把错误对象本身交过来。
      window.addEventListener('error', event => send('error', [event.error || event.message]));
      window.addEventListener('unhandledrejection', event => send('error', ['没有处理的 Promise 错误：', event.reason]));
    })();
    """#

    static func install(on contentController: WKUserContentController) {
        contentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        contentController.add(ConsoleForwarder(), name: name)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        let level = body["level"] as? String ?? "log"
        let text = body["text"] as? String ?? ""
        // privacy: .public：不标的话，系统日志里的文字会显示成 <private>
        switch level {
        case "error": Self.log.error("\(text, privacy: .public)")
        case "warn": Self.log.warning("\(text, privacy: .public)")
        default: Self.log.info("\(text, privacy: .public)")
        }
    }
}
