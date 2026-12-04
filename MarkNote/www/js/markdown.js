// Markdown 相关的纯函数：渲染、勾选任务清单。不碰页面，可以在 node 里测试（Tests/js）。
(function (root, marked) {
  const escapeHtml = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

  marked.use({
    gfm: true,       // 表格、任务清单、删除线
    breaks: true,    // 回车就换行，和手机上打字的习惯一样
    renderer: {
      // 笔记里写的 HTML 原样显示成文字，不执行：网页能调用原生，不能让笔记内容里的脚本跑起来。
      html(token) { return escapeHtml(token.text); },
      // 链接只认 http、https、mailto、tel 和页内 #锚点，其他（比如 javascript:）只显示文字。
      link(token) {
        const text = this.parser.parseInline(token.tokens);
        if (!/^(https?:|mailto:|tel:|#)/i.test(token.href)) return text;
        return `<a href="${escapeHtml(token.href)}">${text}</a>`;
      },
    },
  });

  function render(text) {
    return marked.parse(text);
  }

  // 任务清单那一行：“- [ ] 内容”，也可以是 * + 或 1. 开头，可以在引用 > 里面。
  const TASK = /^(\s*(?:>\s*)*(?:[-*+]|\d+[.)])\s+\[)([ xX])(\])/;
  const FENCE = /^\s*(```|~~~)/;

  // 把第 index 个任务（从 0 数，跳过代码块里的）改成勾上或没勾上，返回新的正文。
  function toggleTask(text, index, checked) {
    const lines = text.split('\n');
    let inCode = false;
    let n = 0;
    for (let i = 0; i < lines.length; i++) {
      if (FENCE.test(lines[i])) { inCode = !inCode; continue; }
      if (inCode || !TASK.test(lines[i])) continue;
      if (n === index) {
        lines[i] = lines[i].replace(TASK, `$1${checked ? 'x' : ' '}$3`);
        return lines.join('\n');
      }
      n++;
    }
    return text;
  }

  const api = { render, toggleTask };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.Markdown = api;
})(this, typeof marked !== 'undefined' ? marked : require('../vendor/marked.umd.js'));
