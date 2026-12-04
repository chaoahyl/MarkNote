// 网页里 Markdown 纯函数的测试：node --test Tests/js
const test = require('node:test');
const assert = require('node:assert/strict');
const { render, toggleTask } = require('../../MarkNote/www/js/markdown.js');

test('任务清单：勾上第 2 个', () => {
  const text = '- [ ] 买牛奶\n- [ ] 写周报\n- [x] 洗车';
  assert.equal(toggleTask(text, 1, true), '- [ ] 买牛奶\n- [x] 写周报\n- [x] 洗车');
});

test('任务清单：取消勾选，大写 X 也认', () => {
  assert.equal(toggleTask('* [X] 完成', 0, false), '* [ ] 完成');
});

test('任务清单：数字列表、引用里的、缩进的都算', () => {
  const text = '1. [ ] 一\n> - [ ] 二\n    - [ ] 三';
  assert.equal(toggleTask(text, 1, true), '1. [ ] 一\n> - [x] 二\n    - [ ] 三');
  assert.equal(toggleTask(text, 2, true), '1. [ ] 一\n> - [ ] 二\n    - [x] 三');
});

test('任务清单：代码块里的不算', () => {
  const text = '```\n- [ ] 代码里的\n```\n- [ ] 真的';
  assert.equal(toggleTask(text, 0, true), '```\n- [ ] 代码里的\n```\n- [x] 真的');
});

test('任务清单：序号超出范围时原样返回', () => {
  assert.equal(toggleTask('- [ ] 一', 3, true), '- [ ] 一');
});

test('渲染和勾选的顺序一致：第 n 个复选框对应第 n 个任务', () => {
  const text = '- [ ] a\n\n```\n- [ ] b\n```\n\n- [x] c';
  const boxes = render(text).match(/<input[^>]*type="checkbox"[^>]*>/g);
  assert.equal(boxes.length, 2);
  assert.ok(!boxes[0].includes('checked') && boxes[1].includes('checked'));
});

test('表格、代码块、回车换行', () => {
  const html = render('| 项目 | 金额 |\n| --- | --- |\n| 电影 | 80 |\n\n```\nlet a = 1\n```\n第一行\n第二行');
  assert.match(html, /<table>/);
  assert.match(html, /<pre><code>let a = 1/);
  assert.match(html, /第一行<br>第二行/);
});

test('笔记里写的 HTML 不执行，只显示成文字', () => {
  const html = render('<script>alert(1)</script>\n\n<img src=x onerror=alert(1)>');
  assert.ok(!html.includes('<script>') && !html.includes('<img'));
  assert.match(html, /&lt;script&gt;/);
});

test('链接：http 保留，javascript: 只留文字', () => {
  assert.match(render('[官网](https://www.kxbuild.net)'), /<a href="https:\/\/www.kxbuild.net">官网<\/a>/);
  const bad = render('[点我](javascript:alert(1))');
  assert.ok(!bad.includes('<a') && bad.includes('点我'));
});
