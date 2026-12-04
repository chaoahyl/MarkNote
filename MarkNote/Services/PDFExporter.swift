//
//  PDFExporter.swift
//  MarkNote
//

import UIKit
import WebKit

/// 把网页内容按 A4 分页导出成 PDF。
///
/// 用网页自己的打印排版（`viewPrintFormatter`），所以 style.css 里 `@media print`
/// 的样式会生效：打印时只留预览内容，按钮和编辑框都藏起来。
enum PDFExporter {
    /// 导出的文件放在临时文件夹的 exports 里，返回文件地址和页数。
    static func export(_ webView: WKWebView, title: String) throws -> (url: URL, pages: Int) {
        let renderer = A4PageRenderer()
        renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, renderer.paperRect, [kCGPDFContextTitle as String: title])
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        for page in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()

        let url = exportsDirectory.appendingPathComponent(fileName(for: title))
        try data.write(to: url, options: .atomic)
        return (url, renderer.numberOfPages)
    }

    static var exportsDirectory: URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 文件名用笔记标题，去掉不能出现在文件名里的字符。
    static func fileName(for title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
            .trimmingCharacters(in: .whitespaces)
        return (cleaned.isEmpty ? "笔记" : cleaned) + ".pdf"
    }
}

/// A4 纸（595 × 842 点，1 点 = 1/72 英寸），四周留白。
private final class A4PageRenderer: UIPrintPageRenderer {
    override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 595.2, height: 841.8) }
    override var printableRect: CGRect { paperRect.insetBy(dx: 42, dy: 48) }
}
