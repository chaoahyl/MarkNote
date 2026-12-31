# 测试

简体中文 | [English](README.en.md)

不构建、安装或启动 iOS App。

```powershell
python3 Tests/run_tests.py            # 装了 Swift 和 Node.js 的 Linux / WSL
python Tests/run_tests.py --wsl Ubuntu   # 在 Windows 上，转到 WSL 里跑
```

## 原生：笔记存储（26 项）

把 `MarkNote/Services/NoteStore.swift`、`MarkNote/Bridge/BridgeError.swift` 和 `NoteStoreTests.swift` 拼在一起，用 Swift 运行。它们只用 Foundation，测的是正式代码本身，临时文件在结束后清理。

- **标题**：取第一行有字的内容、去掉开头的 `#`、太长截断、空笔记叫“无标题”。
- **增删改查**：新建、保存后排到最前、重新打开后笔记还在、删除时 `.md` 文件一起删。
- **安全**：不是 UUID 的 id（比如 `../x`）一律拒绝。
- **修复**：`index.json` 损坏时从 `.md` 文件重建；记录了但文件没了就去掉；有文件没记录就补上。
- **清理**：启动时删掉正文为空或只有空白的笔记。

## 网页：Markdown（9 项）

用 Node.js 自带的测试运行器跑 `Tests/js/markdown.test.js`，加载的是 App 里同一份 `www/js/markdown.js` 和 `www/vendor/marked.umd.js`。

- **渲染**：表格、代码块、回车换行。
- **安全**：笔记里的 HTML 当成文字显示；`javascript:` 链接只留文字，http 链接保留。
- **勾选任务**：按序号勾上、取消（大写 `X` 也认）；数字列表、引用里的、缩进的任务都算，代码块里的不算；序号超出范围时原样返回；渲染出的第 n 个复选框正好对应正文里第 n 个任务。

界面、键盘、PDF、分享和链接需要在真机上验证。

## KXApp 工具链的头文件目录

KXApp 的 Linux Swift 工具链把 `os`、`dispatch` 等头文件目录改名为 `os_org`、`dispatch_org`（编 iOS App 时改用苹果 SDK 的头文件）。在 Linux / WSL 上运行时，脚本会发现这些 `*_org` 目录，在本次测试的临时目录里建好同名软链接并自动加上 `-Xcc -I`，不修改工具链原文件。其他 Swift 工具链没有这些目录，脚本不做任何处理。
