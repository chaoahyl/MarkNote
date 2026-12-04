// 速记本的网页部分：笔记列表、编辑、预览。
// 存取文件、导出 PDF、分享、震动都交给原生：await native.call(...)
const $ = id => document.getElementById(id);

const state = {
  note: null,        // 正在看的笔记 { id, title, created, modified }
  text: '',          // 正文
  dirty: false,      // 有没有改过、还没存
  saveTimer: null,
  fontSize: 17,
};

// ───────── 列表

async function showList() {
  await saveNow();
  const notes = await native.call('notes.list');
  $('note-list').innerHTML = '';
  for (const note of notes) {
    const li = document.createElement('li');
    li.innerHTML = '<span class="title"></span><span class="time"></span>';
    li.querySelector('.title').textContent = note.title;
    li.querySelector('.time').textContent = formatTime(note.modified);
    li.addEventListener('click', safe(() => openNote(note.id)));
    $('note-list').appendChild(li);
  }
  $('note-list').hidden = notes.length === 0;
  $('empty').hidden = notes.length > 0;
  switchView('list-view');
}

function formatTime(ms) {
  const d = new Date(ms);
  const pad = n => String(n).padStart(2, '0');
  const time = `${pad(d.getHours())}:${pad(d.getMinutes())}`;
  return d.toDateString() === new Date().toDateString() ? `今天 ${time}` : `${d.getMonth() + 1}月${d.getDate()}日 ${time}`;
}

// ───────── 打开、新建、删除

async function openNote(id) {
  const { info, text } = await native.call('notes.open', { id });
  state.note = info;
  state.text = text;
  state.dirty = false;
  $('editor').value = text;
  setMode('edit');
  switchView('note-view');
}

async function newNote() {
  const info = await native.call('notes.create', { text: '' });
  await openNote(info.id);
}

async function deleteNote() {
  if (!confirm(`删除“${state.note.title}”？`)) return;
  clearTimeout(state.saveTimer);
  state.dirty = false;
  await native.call('notes.delete', { id: state.note.id });
  native.call('haptic', { style: 'warning' });
  state.note = null;
  await showList();
}

async function goBack() {
  // 一个字都没写就返回，这条空笔记直接删掉
  if (state.note && state.text.trim() === '') {
    clearTimeout(state.saveTimer);
    state.dirty = false;
    await native.call('notes.delete', { id: state.note.id });
  }
  state.note = null;
  await showList();
}

// ───────── 自动保存：停手 0.6 秒后存一次

function onInput() {
  keepCaretVisible();
  state.text = $('editor').value;
  state.dirty = true;
  clearTimeout(state.saveTimer);
  state.saveTimer = setTimeout(saveNow, 600);
}

// 在末尾打字时，编辑框滚到底，让新打的那一行露出来（WKWebView 不一定会自己滚过去）
function keepCaretVisible() {
  const editor = $('editor');
  if (editor.selectionEnd === editor.value.length) editor.scrollTop = editor.scrollHeight;
}

async function saveNow() {
  clearTimeout(state.saveTimer);
  if (!state.dirty || !state.note) return;
  state.dirty = false;
  state.note = await native.call('notes.save', { id: state.note.id, text: state.text });
}

// ───────── 编辑 / 预览

function setMode(mode) {
  const preview = mode === 'preview';
  $('tab-edit').classList.toggle('on', !preview);
  $('tab-preview').classList.toggle('on', preview);
  $('editor').hidden = preview;
  $('preview').hidden = !preview;
  $('tools').hidden = !preview;
  if (preview) {
    $('editor').blur();
    renderPreview();
  }
}

function renderPreview() {
  $('preview').innerHTML = Markdown.render(state.text);
  // marked 生成的复选框是 disabled 的，打开它，勾选时改回正文
  $('preview').querySelectorAll('input[type=checkbox]').forEach((box, index) => {
    box.disabled = false;
    box.addEventListener('change', () => {
      state.text = Markdown.toggleTask(state.text, index, box.checked);
      $('editor').value = state.text;
      state.dirty = true;
      saveNow();
      native.call('haptic', { style: 'light' });
    });
  });
}

// ───────── 目录

function showTOC() {
  const list = $('toc-list');
  list.innerHTML = '';
  const headings = $('preview').querySelectorAll('h1, h2, h3');
  for (const h of headings) {
    const li = document.createElement('li');
    li.textContent = h.textContent;
    li.className = 'level-' + h.tagName[1];
    li.addEventListener('click', () => {
      $('toc').hidden = true;
      h.scrollIntoView({ behavior: 'smooth', block: 'start' });
    });
    list.appendChild(li);
  }
  if (headings.length === 0) list.innerHTML = '<li class="none">这条笔记没有标题</li>';
  $('toc').hidden = false;
}

// ───────── 字号（存在原生的 UserDefaults）

function applyFontSize(size) {
  state.fontSize = Math.min(27, Math.max(13, size));
  document.documentElement.style.setProperty('--font-size', state.fontSize + 'px');
}

async function changeFontSize(delta) {
  applyFontSize(state.fontSize + delta);
  await native.call('settings.set', { fontSize: state.fontSize });
}

// ───────── 导出 PDF 并分享

async function exportPDF() {
  await saveNow();
  const pdf = await native.call('pdf.export', { title: state.note.title });
  console.log(`导出 ${pdf.file}：${pdf.pages} 页，${pdf.bytes} 字节`);
  const result = await native.call('share', { file: pdf.file });
  if (result.completed) native.call('haptic', { style: 'success' });
}

// ───────── 原生 → 网页

window.onNativeEvent = function (event) {
  if (event.type === 'willResignActive') saveNow();   // 退到后台前马上存
  if (event.type === 'keyboard') {
    // 页面高度减去键盘挡住的部分（style.css 里的 --keyboard）
    document.documentElement.style.setProperty('--keyboard', event.height + 'px');
    keepCaretVisible();
  }
};

// ───────── 启动

function switchView(id) {
  for (const view of document.querySelectorAll('.view')) view.hidden = view.id !== id;
}

// 按钮出错时弹个提示，不让 Promise 错误悄悄丢掉
const safe = fn => async (...args) => {
  try { await fn(...args); } catch (error) { console.error(error); alert(error.message || String(error)); }
};

$('new-note').addEventListener('click', safe(newNote));
$('back').addEventListener('click', safe(goBack));
$('delete').addEventListener('click', safe(deleteNote));
$('tab-edit').addEventListener('click', () => setMode('edit'));
$('tab-preview').addEventListener('click', () => setMode('preview'));
$('editor').addEventListener('input', onInput);
$('toc-button').addEventListener('click', showTOC);
$('toc-close').addEventListener('click', () => { $('toc').hidden = true; });
$('smaller').addEventListener('click', safe(() => changeFontSize(-2)));
$('larger').addEventListener('click', safe(() => changeFontSize(2)));
$('export').addEventListener('click', safe(exportPDF));

safe(async () => {
  applyFontSize((await native.call('settings.get')).fontSize);
  await showList();
})();
