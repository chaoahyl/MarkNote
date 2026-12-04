// NoteStore 的测试：python3 Tests/run_tests.py 会把它和 NoteStore.swift 拼在一起，在 Linux 上直接运行。

var passed = 0
var failed = 0

func check(_ condition: @autoclosure () throws -> Bool, _ name: String, line: Int = #line) {
    do {
        if try condition() { passed += 1; return }
        print("✗ \(name)（第 \(line) 行）")
    } catch {
        print("✗ \(name)（第 \(line) 行）抛出错误：\(error)")
    }
    failed += 1
}

func throwsError(_ body: () throws -> Void) -> Bool {
    do { try body(); return false } catch { return true }
}

/// 每个测试用一个新的临时文件夹，时间由测试控制。
final class Clock {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
    func tick(_ seconds: TimeInterval = 60) { date += seconds }
}

func makeFolder() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("marknote-tests-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

// MARK: - 标题

check(NoteStore.title(of: "# 周末计划\n- [ ] 买牛奶") == "周末计划", "标题去掉开头的 #")
check(NoteStore.title(of: "\n\n  ### 三级标题  \n正文") == "三级标题", "跳过空行，去掉前后空格")
check(NoteStore.title(of: "普通的第一行\n第二行") == "普通的第一行", "没有 # 也取第一行")
check(NoteStore.title(of: "") == "无标题", "空笔记叫“无标题”")
check(NoteStore.title(of: "#\n# \n真正的标题") == "真正的标题", "只有 # 的行不算")
check(NoteStore.title(of: String(repeating: "长", count: 50)) == String(repeating: "长", count: 40) + "…", "超过 40 个字截断")

// MARK: - 新建、保存、列表

do {
    let folder = makeFolder(), clock = Clock()
    let store = NoteStore(directory: folder, now: { clock.date })
    check(store.list().isEmpty, "新文件夹里没有笔记")

    let a = try store.create(text: "# 第一条")
    clock.tick()
    let b = try store.create(text: "# 第二条")
    check(store.list().map(\.id) == [b.id, a.id], "新建的排在前面")
    check(FileManager.default.fileExists(atPath: folder.appendingPathComponent(a.id + ".md").path), "每条笔记一个 .md 文件")

    clock.tick()
    let saved = try store.save(id: a.id, text: "# 改过的第一条\n内容")
    check(saved.title == "改过的第一条", "保存时更新标题")
    check(saved.modified == clock.date && saved.created == a.created, "保存时更新修改时间，不动创建时间")
    check(store.list().first?.id == a.id, "改过的排到最前")
    check(try store.text(of: a.id) == "# 改过的第一条\n内容", "读回正文")

    // 换一个 NoteStore 实例，相当于关掉 App 再打开
    let reopened = NoteStore(directory: folder, now: { clock.date })
    check(reopened.list() == store.list(), "重新打开后笔记和顺序都在")
    check(try reopened.text(of: b.id) == "# 第二条", "重新打开后正文还在")

    try store.delete(id: b.id)
    check(store.list().map(\.id) == [a.id], "删除后列表里没有了")
    check(!FileManager.default.fileExists(atPath: folder.appendingPathComponent(b.id + ".md").path), "删除后文件也没了")
    check(throwsError { _ = try store.text(of: b.id) }, "读已删除的笔记报错")
} catch {
    check(false, "新建、保存、列表：\(error)")
}

// MARK: - 启动时清理空笔记

do {
    let store = NoteStore(directory: makeFolder())
    let kept = try store.create(text: "# 有内容")
    try store.create(text: "")
    try store.create(text: "  \n\n ")
    store.deleteEmptyNotes()
    check(store.list().map(\.id) == [kept.id], "空笔记和只有空白的笔记被删掉，有内容的留下")
} catch {
    check(false, "清理空笔记：\(error)")
}

// MARK: - 网页传来的 id 不可信

do {
    let store = NoteStore(directory: makeFolder())
    check(throwsError { _ = try store.text(of: "../../secret") }, "不是 UUID 的 id 报错")
    check(throwsError { try store.delete(id: "../index") }, "删除时也检查 id")
    check(throwsError { _ = try store.save(id: UUID().uuidString, text: "x") }, "保存不存在的笔记报错")
}

// MARK: - index.json 和文件对不上时自动修复

do {
    let folder = makeFolder(), clock = Clock()
    let store = NoteStore(directory: folder, now: { clock.date })
    let a = try store.create(text: "# 留下的")
    let b = try store.create(text: "# 文件被删的")

    try FileManager.default.removeItem(at: folder.appendingPathComponent(b.id + ".md"))
    let orphan = UUID().uuidString
    try "# 没有记录的文件".write(to: folder.appendingPathComponent(orphan + ".md"), atomically: true, encoding: .utf8)
    try "不是笔记".write(to: folder.appendingPathComponent("readme.md"), atomically: true, encoding: .utf8)

    let repaired = NoteStore(directory: folder, now: { clock.date })
    check(Set(repaired.list().map(\.id)) == [a.id, orphan], "去掉没文件的记录，补上没记录的文件，不认非 UUID 文件名")
    check(repaired.list().first { $0.id == orphan }?.title == "没有记录的文件", "补上的笔记从正文取标题")

    try "坏掉的 JSON {".write(to: folder.appendingPathComponent("index.json"), atomically: true, encoding: .utf8)
    let rebuilt = NoteStore(directory: folder, now: { clock.date })
    check(Set(rebuilt.list().map(\.id)) == [a.id, orphan], "index.json 坏了就从文件重建")
    check(try rebuilt.text(of: a.id) == "# 留下的", "重建后正文不受影响")
} catch {
    check(false, "自动修复：\(error)")
}

print(failed == 0 ? "✓ 全部 \(passed) 项通过" : "\(failed) 项失败，\(passed) 项通过")
exit(failed == 0 ? 0 : 1)
