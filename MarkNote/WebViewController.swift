//
//  WebViewController.swift
//  MarkNote
//
//  Created on 2026/12/04.
//

import UIKit
import WebKit
import SafariServices

/// 速记本的主界面：整个界面是一个 WKWebView，加载 App 里自带的 www/index.html。
///
/// 网页 → 原生：网页里 `await native.call("notes.list")`，由 Bridge 分发（功能在 NativeActions.swift 里注册）。
/// 原生 → 网页：`callJS("onNativeEvent", ["type": ...])`。
class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, UIScrollViewDelegate {

    var webView: WKWebView!
    let bridge = Bridge()
    let store = NoteStore(directory: NoteStore.defaultDirectory())
    private let progressView = UIProgressView(progressViewStyle: .bar)
    private var progressObservation: NSKeyValueObservation?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let contentController = WKUserContentController()
        // contentController 会一直持有 bridge；bridge 里的处理函数都用 [weak self]，不会循环引用。
        contentController.addScriptMessageHandler(bridge, contentWorld: .page, name: Bridge.name)
        #if DEBUG
        ConsoleForwarder.install(on: contentController)
        #endif
        registerActions()
        store.deleteEmptyNotes()

        let config = WKWebViewConfiguration()
        config.userContentController = contentController

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        // 单页应用，没有“上一页”，关掉左滑返回；长按链接也不要弹出网页预览。
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsLinkPreview = false
        // 整页不滚动、不回弹，滚动只发生在网页里的列表和预览区域。
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        // 键盘弹出时 WebKit 还会自己把整页往上推，交给代理推回去（见 scrollViewDidScroll）。
        webView.scrollView.delegate = self
        // 网页加载完之前透出原生背景色，深色模式下打开时不会先闪一下白。
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        progressView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(progressView)

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            progressView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            progressView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            guard let self else { return }
            self.progressView.progress = Float(webView.estimatedProgress)
            self.progressView.isHidden = webView.estimatedProgress >= 1
        }

        // 键盘弹出、收起时，把键盘挡住网页的高度告诉网页，网页自己把页面变矮，输入框就不会被挡住。
        // （只把 WKWebView 的外框变矮不行：网页内部的排版高度不跟着变。）
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let keyboard = self.view.convert(frame, from: nil)
            let covered = max(0, self.webView.frame.maxY - keyboard.minY)
            self.callJS("onNativeEvent", ["type": "keyboard", "height": covered])
        }

        // App 退到后台前告诉网页，让它把还没存的内容马上存掉。
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.callJS("onNativeEvent", ["type": "willResignActive"])
        }

        loadStartPage()
    }

    deinit {
        let contentController = webView?.configuration.userContentController
        contentController?.removeScriptMessageHandler(forName: Bridge.name, contentWorld: .page)
        contentController?.removeScriptMessageHandler(forName: ConsoleForwarder.name)
    }

    private func loadStartPage() {
        guard let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www") else {
            webView.loadHTMLString("<h1>www/index.html not found in the bundle</h1>", baseURL: nil)
            return
        }
        // Grant read access to the whole www folder so relative assets resolve.
        webView.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
    }

    // MARK: - native → JS

    /// Calls `window.<function>(payload)` in the page.
    func callJS(_ function: String, _ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.\(function) && window.\(function)(\(json))")
    }

    // MARK: - UIScrollViewDelegate

    /// 整页永远停在最上面：键盘弹出时 WebKit 会把整页往上推来露出输入框，标题栏就被顶出了屏幕。
    /// 网页已经按键盘高度变矮，输入框本来就在键盘上面，这里把整页推回去。
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView.contentOffset != .zero { scrollView.contentOffset = .zero }
    }

    // MARK: - WKNavigationDelegate

    /// 网页要跳转时先问这里：App 自带的页面放行，外部链接拦下来，用 App 内的 Safari 页面打开。
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { return decisionHandler(.cancel) }
        if url.isFileURL {
            return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
        if url.scheme == "http" || url.scheme == "https" {
            present(SFSafariViewController(url: url), animated: true)
        } else {
            UIApplication.shared.open(url)   // mailto:、tel: 这类交给系统
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        webView.loadHTMLString("<h2>Failed to load</h2><p>\(error.localizedDescription)</p>", baseURL: nil)
    }

    // MARK: - WKUIDelegate

    /// 网页里的 alert()。WKWebView 默认不显示，要原生自己弹。
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    /// 网页里的 confirm()。不实现的话，confirm() 不弹窗，直接返回 false。
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .destructive) { _ in completionHandler(true) })
        present(alert, animated: true)
    }
}
