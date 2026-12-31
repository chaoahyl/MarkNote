# MarkNote 速记本

简体中文 | [English](README.en.md)

用 WKWebView 做的 Markdown 笔记 App：界面是 App 里自带的网页（HTML + CSS + JS），存文件、导出 PDF、分享、震动这些交给原生 Swift。最低支持 iOS 15。

- **笔记列表**：最近改过的排在前面，新建后一个字没写就返回会自动删掉。
- **编辑 / 预览**：左边写 Markdown，切到预览看排版（标题、列表、任务清单、表格、引用、代码）；停手 0.6 秒自动保存，App 退到后台前也会马上存。
- **任务清单**：预览里直接勾选 `- [ ]`，正文跟着改。
- **目录、字号**：按标题生成目录，点一下滚过去；字号可调，下次打开还是这个大小。
- **导出 PDF**：按 A4 分页，用系统面板分享、打印或存到文件。
- **链接**：笔记里的网址在 App 内的 Safari 页面打开，不会把整个 App 跳走。

笔记保存在使用者设备的本地文件夹里（每条笔记一个 `.md` 文件，另有一份 `index.json`），不上传任何数据。

## 网页和原生怎么配合

| 方向 | 位置 | 做法 |
| --- | --- | --- |
| 网页 → 原生（有返回值） | `www/js/bridge.js`、`Bridge/Bridge.swift` | 网页 `await native.call("notes.save", {...})`，原生用 `WKScriptMessageHandlerWithReply` 收到后回复，网页拿到的是 Promise 结果；原生出错时 Promise 被 reject，带着错误说明 |
| 原生提供的功能 | `Bridge/NativeActions.swift` | 每个功能注册一个名字：`notes.*`、`settings.*`、`pdf.export`、`share`、`haptic`。分享要等用户关掉面板，用异步的 `onAsync` 注册 |
| 原生 → 网页 | `WebViewController.swift` | `callJS("onNativeEvent", [...])` 调用网页里的函数：键盘挡住的高度、App 即将退到后台 |
| 页面跳转 | `WebViewController.swift` | `WKNavigationDelegate` 只放行 App 自带的页面；http/https 链接用 `SFSafariViewController` 打开，`mailto:`、`tel:` 交给系统 |
| 网页弹窗 | `WebViewController.swift` | `WKUIDelegate` 用原生弹窗实现 `alert()` 和 `confirm()`（不实现的话 `confirm()` 直接返回 false） |
| 导出 PDF | `Services/PDFExporter.swift` | `viewPrintFormatter()` 按 A4 纸分页，网页里的 `@media print` 样式会生效（只印正文、黑字白底、12pt） |
| 网页日志 | `Bridge/ConsoleForwarder.swift` | 页面加载前注入脚本，把 `console.log` 和未处理的错误转给原生，写进系统日志，在 VS Code 或 `kxapp run --wait-logs` 里看得到。只在 Debug 版本里装 |

### 让网页用起来像原生

- 深色模式：CSS 的 `prefers-color-scheme`；WKWebView 的 `isOpaque` 设为 false、背景用系统颜色，深色模式下打开不会先闪一下白。
- 禁止双指缩放（viewport `user-scalable=no`）、整页不回弹（`scrollView.bounces = false`）、按钮和列表不能长按选字。
- 键盘：原生监听键盘位置，把挡住的高度告诉网页，网页把页面变矮，正在输入的那一行不会被挡住。
- 关掉左滑返回和长按链接预览：这是单页应用，没有“上一页”。

## 安全

- 网页传给原生的笔记 id 只接受 UUID，防止 `../` 这样的路径跑出笔记文件夹；分享只接受导出文件夹里已有的文件名。
- Markdown 里的 HTML 一律当成文字显示，链接只允许 http、https、mailto、tel 和页内锚点，不会执行笔记里的脚本。

## 第三方代码

`www/vendor/marked.umd.js` 是 [marked](https://github.com/markedjs/marked) 18.4.0（MIT 许可，见同目录的 `marked.LICENSE.txt`），用来把 Markdown 转成 HTML。直接放进 App，不需要联网。

`www/vendor/framework7-icons/` 是 [Framework7 Icons](https://github.com/framework7io/framework7-icons) 5.0.5（MIT 许可，见同目录的 `LICENSE`），iOS 风格的图标字体，按钮上的图标都来自它。只带了 woff2 字体和一个精简的样式表，也不需要联网。

工程用 KXApp 的「iOS 应用（WKWebView 套壳 / H5）」模板新建，去掉了模板的 `www/app.js`。显示名、开发语言（简体中文）和只支持竖屏由构建设置生成。

## 开发环境与个人配置

工程使用 [KXApp](https://www.kxapp.com/) 开发。阅读源码和运行测试不需要填写作者的账号；构建、签名和真机运行时，使用者需要自行准备工具许可及适用的签名材料。

### 1. 安装工具

按 KXApp 官网说明安装工具，并完成自己的许可配置。根目录的 `buildServer.json` 和 `AGENTS.md` 由编辑器插件生成，包含本机路径，已排除在 Git 之外；克隆项目后由自己的编辑器环境重新生成。

### 2. 配置应用标识与开发者团队

将示例复制为本机配置文件：

```powershell
Copy-Item Config/signing.example.json Config/signing.local.json
```

修改 `Config/signing.local.json` 中的 `com.example.marknote` 和 `YOUR_TEAM_ID`，分别填写自己可用的 Bundle ID 和 Apple Developer Team ID。Debug、Release 两组配置都需要替换，并与自己的描述文件匹配。

```powershell
kxapp project settings dump MarkNote.xcodeproj --ops Config/signing.local.json --json
kxapp project settings apply MarkNote.xcodeproj --ops Config/signing.local.json --json
```

`dump --ops` 只预览不写入，`apply` 会更新本地工程文件。不要手动编辑 `project.pbxproj`。原项目标识 `so.phonegame.marknote` 不能当成使用者自己的签名授权。

### 3. 准备自己的签名材料

在本机创建 `keychain/`，放入自己导出的 `.p12` 证书和匹配 Bundle ID 的 `.mobileprovision` 描述文件，再复制密码示例：

```powershell
New-Item -ItemType Directory -Path keychain -Force
Copy-Item Config/password.properties.example keychain/password.properties
```

编辑 `keychain/password.properties`，填写自己的证书文件名及密码。`keychain/`、本机签名配置、证书和私钥都已加入忽略规则，不要在仓库、Issue、截图或日志中公开。

### 4. 构建与真机运行

```powershell
kxapp build MarkNote.xcodeproj --json --no-ipa
kxapp run MarkNote.xcodeproj --json
```

真机运行需要使用者自己的已信任设备与开发签名。

## 代码组织

`AppDelegate.swift` 是程序入口；`SceneDelegate.swift` 创建窗口；`WebViewController.swift` 是唯一的界面，整个界面是一个 WKWebView。

| 目录 | 职责 |
| --- | --- |
| `MarkNote/Bridge` | 网页和原生之间的桥 `Bridge`、原生功能注册 `NativeActions`、错误类型 `BridgeError`、网页日志转发 `ConsoleForwarder` |
| `MarkNote/Services` | 笔记的本地读写 `NoteStore`、PDF 导出 `PDFExporter` |
| `MarkNote/www` | 网页：`index.html`、`style.css`；`js/bridge.js` 调用原生，`js/markdown.js` 渲染 Markdown 和勾选任务，`js/app.js` 是界面逻辑 |
| `MarkNote/www/vendor` | marked、Framework7 Icons |
| `Tests` | 笔记存储和 Markdown 的测试 |

`MarkNote` 是同步文件夹，新增的文件会自动纳入 target，`www` 整个文件夹原样打进 App。测试代码在 target 之外。

## 视频教程

这个项目配有视频系列「速记本实战」（5 集），一步一步用 KXApp 从新建项目做到完成。第 1 集：

- B 站：<https://www.bilibili.com/video/BV1j9CLzeEAX>
- YouTube（英文配音）：<https://youtu.be/iybrim7MXZ0>

仓库里是最终版本。跟着视频做的时候，可以按下表找到每一集新建或改动的文件：

| 集 | 内容 | 新建 | 改动 |
| --- | --- | --- | --- |
| 01 | 用 WKWebView 模板新建项目，网页写出笔记界面 | `www/style.css`、`www/js/markdown.js`、`www/vendor/` | `www/index.html`；删掉模板的 `www/app.js`，原生代码不动 |
| 02 | JSBridge：网页调用原生保存笔记 | `Bridge/Bridge.swift`、`Bridge/BridgeError.swift`、`Bridge/NativeActions.swift`、`Services/NoteStore.swift`、`www/js/bridge.js`、`www/js/app.js` | `WebViewController.swift` 注册桥、实现 `alert` 和 `confirm`（删除前确认）、退到后台前通知网页保存 |
| 03 | 原生能力：导出 PDF、分享和打开链接 | `Services/PDFExporter.swift` | `NativeActions.swift` 加 `pdf.export`、`share`、`haptic`；`WebViewController.swift` 拦截外部链接；`style.css` 加打印样式 |
| 04 | 让网页用起来像原生 | `Tests/`、`www/vendor/framework7-icons/` | `index.html` 按钮换成图标；`style.css` 深色模式、复选框、目录面板；`WebViewController.swift` 关掉左滑返回、长按预览、整页滚动和回弹，处理键盘；`app.js` 任务勾选、目录、字号；`NativeActions.swift` 加 `settings.*`；`markdown.js` 加 `toggleTask` |
| 05 | 在 Windows 上调试网页，换图标，系列回顾 | `Bridge/ConsoleForwarder.swift` | `WebViewController.swift` 在 Debug 版本里装上日志转发；右键根目录的 `MarkNote-AppIcon-1024.png` 选「KXApp：用图片设为应用图标」，写进 `Assets.xcassets/AppIcon.appiconset` |

## 验证

测试不构建 App，在 Linux / WSL 上用 Swift 和 Node.js 运行，见 [Tests/README.md](Tests/README.md)。

## 许可证

[MIT](LICENSE)
