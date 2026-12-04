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

    private static let script = """
    (function () {
      const text = value => value instanceof Error ? value.message
        : typeof value === 'string' ? value : JSON.stringify(value);
      const send = (level, values) =>
        window.webkit.messageHandlers.console.postMessage({ level, text: values.map(text).join(' ') });
      for (const level of ['log', 'info', 'warn', 'error']) {
        const original = console[level];
        console[level] = function (...values) { send(level, values); original.apply(console, values); };
      }
      window.addEventListener('error', event => {
        const file = (event.filename || '').split('/').pop();
        send('error', [`${event.message}（${file} 第 ${event.lineno} 行）`]);
      });
      window.addEventListener('unhandledrejection', event => send('error', ['没有处理的 Promise 错误：', event.reason]));
    })();
    """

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
