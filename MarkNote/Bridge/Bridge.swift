//
//  Bridge.swift
//  MarkNote
//

import WebKit

/// 网页调用原生的唯一入口。
///
/// 网页里写 `await native.call("notes.list")`（见 www/js/bridge.js），消息送到这里，
/// 按 action 找到对应的处理函数。处理函数的返回值会变成网页里 Promise 的结果，
/// 抛出的错误会变成 Promise 的 reject。
///
/// 用的是 iOS 14 起才有的 `WKScriptMessageHandlerWithReply`：每条消息自带一个 replyHandler，
/// 不用像 `postMessage` + `evaluateJavaScript` 那样自己给每次调用编号、再按编号回调。
final class Bridge: NSObject, WKScriptMessageHandlerWithReply {
    static let name = "native"

    typealias Args = [String: Any]
    typealias Reply = (Result<Any?, Error>) -> Void

    private var handlers: [String: (Args, @escaping Reply) -> Void] = [:]

    /// 注册一个马上就能返回结果的功能。
    func on(_ action: String, _ handler: @escaping (Args) throws -> Any?) {
        handlers[action] = { args, reply in reply(Result { try handler(args) }) }
    }

    /// 注册一个要等一会儿才有结果的功能（比如分享面板关掉以后才回复）。
    func onAsync(_ action: String, _ handler: @escaping (Args, @escaping Reply) -> Void) {
        handlers[action] = handler
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? Args, let action = body["action"] as? String else {
            return replyHandler(nil, "消息格式不对")
        }
        guard let handler = handlers[action] else {
            return replyHandler(nil, "原生没有这个功能：\(action)")
        }
        let args = body["args"] as? Args ?? [:]
        handler(args) { result in
            switch result {
            case .success(let value):
                replyHandler(value ?? NSNull(), nil)
            case .failure(let error):
                replyHandler(nil, error.localizedDescription)
            }
        }
    }
}
