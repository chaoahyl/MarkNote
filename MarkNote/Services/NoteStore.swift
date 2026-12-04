//
//  NoteStore.swift
//  MarkNote
//

import Foundation

/// 一条笔记的信息。正文不在这里，另外存在 `<id>.md` 文件里。
struct NoteInfo: Codable, Equatable {
    var id: String
    var title: String
    var created: Date
    var modified: Date
}

/// 笔记存在 App 的 Documents/Notes 文件夹里：每条笔记一个 .md 文件，
/// 另有一份 index.json 记标题和时间，打开列表时不用把每个文件都读一遍。
///
/// 不用网页的 localStorage：系统空间不够时可能清掉网页数据，存成文件也方便以后导出和备份。
/// 只用 Foundation，可以在 Linux 上直接测试（Tests/run_tests.py）。
final class NoteStore {
    let directory: URL
    private var index: [NoteInfo] = []
    private let now: () -> Date

    init(directory: URL, now: @escaping () -> Date = Date.init) {
        self.directory = directory
        self.now = now
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        index = loadIndex()
    }

    static func defaultDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notes", isDirectory: true)
    }

    // MARK: - 读

    /// 所有笔记，最近改过的在前面。
    func list() -> [NoteInfo] {
        index.sorted { $0.modified > $1.modified }
    }

    func info(of id: String) throws -> NoteInfo {
        guard let info = index.first(where: { $0.id == id }) else { throw BridgeError("找不到这条笔记") }
        return info
    }

    func text(of id: String) throws -> String {
        _ = try info(of: id)
        return try String(contentsOf: try fileURL(id), encoding: .utf8)
    }

    // MARK: - 写

    @discardableResult
    func create(text: String = "") throws -> NoteInfo {
        let date = now()
        let info = NoteInfo(id: UUID().uuidString, title: Self.title(of: text), created: date, modified: date)
        try text.write(to: try fileURL(info.id), atomically: true, encoding: .utf8)
        index.append(info)
        try saveIndex()
        return info
    }

    @discardableResult
    func save(id: String, text: String) throws -> NoteInfo {
        guard let i = index.firstIndex(where: { $0.id == id }) else { throw BridgeError("找不到这条笔记") }
        try text.write(to: try fileURL(id), atomically: true, encoding: .utf8)
        index[i].title = Self.title(of: text)
        index[i].modified = now()
        try saveIndex()
        return index[i]
    }

    func delete(id: String) throws {
        let url = try fileURL(id)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        index.removeAll { $0.id == id }
        try saveIndex()
    }

    /// 删掉正文是空的笔记。新建后一个字没写、App 就被关掉时会留下这种笔记，启动时清理一次。
    func deleteEmptyNotes() {
        for info in index {
            let text = (try? self.text(of: info.id)) ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try? delete(id: info.id)
            }
        }
    }

    // MARK: - 标题

    /// 标题取第一行有字的内容，去掉开头的 #，太长就截断。
    static func title(of text: String) -> String {
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let title = line.drop(while: { $0 == "#" || $0 == " " }).trimmingCharacters(in: .whitespaces)
            if !title.isEmpty {
                return title.count > 40 ? String(title.prefix(40)) + "…" : title
            }
        }
        return "无标题"
    }

    // MARK: - 文件

    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    /// id 是网页传过来的，只接受 UUID，防止 "../" 这样的路径跑出笔记文件夹。
    private func fileURL(_ id: String) throws -> URL {
        guard UUID(uuidString: id) != nil else { throw BridgeError("笔记 id 不对") }
        return directory.appendingPathComponent(id + ".md")
    }

    private func saveIndex() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(index).write(to: indexURL, options: .atomic)
    }

    /// 读 index.json，再和文件夹里实际的 .md 文件对一遍：
    /// 文件没了就去掉这条，有文件没记录就补上。index.json 坏了也能从文件重建。
    private func loadIndex() -> [NoteInfo] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var saved = (try? Data(contentsOf: indexURL)).flatMap { try? decoder.decode([NoteInfo].self, from: $0) } ?? []

        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey])) ?? []
        let ids = Set(files.filter { $0.pathExtension == "md" }.map { $0.deletingPathExtension().lastPathComponent }.filter { UUID(uuidString: $0) != nil })

        let before = saved
        saved.removeAll { !ids.contains($0.id) }
        for id in ids.subtracting(saved.map(\.id)) {
            let url = directory.appendingPathComponent(id + ".md")
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey])
            let modified = values?.contentModificationDate ?? now()
            let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            saved.append(NoteInfo(id: id, title: Self.title(of: text), created: values?.creationDate ?? modified, modified: modified))
        }
        if saved != before {
            index = saved
            try? saveIndex()
        }
        return saved
    }
}
