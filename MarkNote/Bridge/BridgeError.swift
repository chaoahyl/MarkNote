//
//  BridgeError.swift
//  MarkNote
//

import Foundation

/// 回给网页的错误，文字会原样出现在网页的 catch 里。
struct BridgeError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

extension Dictionary where Key == String, Value == Any {
    /// 取一个必填的字符串参数，没有就报错。
    func string(_ key: String) throws -> String {
        guard let value = self[key] as? String else { throw BridgeError("缺少参数：\(key)") }
        return value
    }
}
