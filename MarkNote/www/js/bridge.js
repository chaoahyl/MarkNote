// 网页调用原生：await native.call('notes.list')
// 原生那边是 Bridge.swift（WKScriptMessageHandlerWithReply），
// 原生的返回值就是这里 Promise 的结果，原生报错就是 reject。
window.native = {
  call(action, args = {}) {
    const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.native;
    if (!handler) return Promise.reject(new Error('不在 App 里运行，没有原生桥'));
    return handler.postMessage({ action, args });
  },
};
