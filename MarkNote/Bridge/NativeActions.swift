//
//  NativeActions.swift
//  MarkNote
//

import UIKit

/// 网页能调用的原生功能。网页里 `await native.call("名字", 参数)`。
extension WebViewController {

    func registerActions() {
        // MARK: 笔记（存成 .md 文件）

        bridge.on("notes.list") { [weak self] _ in
            self?.store.list().map(Self.json) ?? []
        }
        bridge.on("notes.open") { [weak self] args in
            guard let self else { return nil }
            let id = try args.string("id")
            return ["info": Self.json(try self.store.info(of: id)), "text": try self.store.text(of: id)]
        }
        bridge.on("notes.create") { [weak self] args in
            guard let self else { return nil }
            return Self.json(try self.store.create(text: args["text"] as? String ?? ""))
        }
        bridge.on("notes.save") { [weak self] args in
            guard let self else { return nil }
            return Self.json(try self.store.save(id: try args.string("id"), text: try args.string("text")))
        }
        bridge.on("notes.delete") { [weak self] args in
            try self?.store.delete(id: try args.string("id"))
            return nil
        }

        // MARK: 设置（存在 UserDefaults）

        bridge.on("settings.get") { _ in
            let size = UserDefaults.standard.integer(forKey: "fontSize")
            return ["fontSize": size == 0 ? 17 : size]
        }
        bridge.on("settings.set") { args in
            if let size = args["fontSize"] as? Int {
                UserDefaults.standard.set(size, forKey: "fontSize")
            }
            return nil
        }

        // MARK: 导出和分享

        bridge.on("pdf.export") { [weak self] args in
            guard let self else { return nil }
            let pdf = try PDFExporter.export(self.webView, title: args["title"] as? String ?? "笔记")
            let bytes = (try? pdf.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return ["file": pdf.url.lastPathComponent, "pages": pdf.pages, "bytes": bytes]
        }
        // 弹出系统分享面板，面板关掉以后才回复网页：用户分享了还是取消了。
        bridge.onAsync("share") { [weak self] args, reply in
            guard let self else { return }
            do {
                let file = try args.string("file")
                // 只能分享刚导出的文件：文件名里不许有 "/"，防止网页指定别的路径。
                guard !file.contains("/") else { throw BridgeError("文件名不对") }
                let url = PDFExporter.exportsDirectory.appendingPathComponent(file)
                guard FileManager.default.fileExists(atPath: url.path) else { throw BridgeError("文件不存在") }
                let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                sheet.popoverPresentationController?.sourceView = self.view
                sheet.completionWithItemsHandler = { activity, completed, _, _ in
                    reply(.success(["completed": completed, "activity": activity?.rawValue ?? ""]))
                }
                self.present(sheet, animated: true)
            } catch {
                reply(.failure(error))
            }
        }

        // MARK: 震动

        bridge.on("haptic") { args in
            switch args["style"] as? String {
            case "success": UINotificationFeedbackGenerator().notificationOccurred(.success)
            case "warning": UINotificationFeedbackGenerator().notificationOccurred(.warning)
            default: UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            return nil
        }
    }

    /// NoteInfo → 网页能直接用的字典，时间换成毫秒数（JS 的 Date 用毫秒）。
    static func json(_ info: NoteInfo) -> [String: Any] {
        ["id": info.id, "title": info.title,
         "created": info.created.timeIntervalSince1970 * 1000,
         "modified": info.modified.timeIntervalSince1970 * 1000]
    }
}
