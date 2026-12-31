# Tests

[简体中文](README.md) | English

These tests don't build, install or launch the iOS app.

```powershell
python3 Tests/run_tests.py               # on Linux / WSL with Swift and Node.js
python Tests/run_tests.py --wsl Ubuntu   # on Windows, runs inside WSL
```

## Native: note storage (26 checks)

The script joins `MarkNote/Services/NoteStore.swift`, `MarkNote/Bridge/BridgeError.swift` and `NoteStoreTests.swift` and runs them with Swift. They only use Foundation, so the real app code is tested. Temporary files are cleaned up at the end.

- **Titles**: use the first line with text, drop the leading `#`, shorten long titles, and name empty notes "无标题" (Untitled).
- **Create, read, update, delete**: saved notes move to the top, notes are still there after reopening, and deleting a note removes its `.md` file.
- **Security**: ids that aren't UUIDs, such as `../x`, are always rejected.
- **Repair**: a damaged `index.json` is rebuilt from the `.md` files; entries without a file are removed, and files without an entry are added.
- **Cleanup**: notes that are empty or only contain spaces are removed at launch.

## Web: Markdown (9 checks)

Node.js's built-in test runner runs `Tests/js/markdown.test.js` against the same `www/js/markdown.js` and `www/vendor/marked.umd.js` that ship in the app.

- **Rendering**: tables, code blocks and line breaks.
- **Security**: HTML in a note is shown as text; `javascript:` links keep only their text, while http links stay.
- **Ticking tasks**: tasks are ticked and unticked by index (an uppercase `X` works too); tasks in numbered lists, in quotes and with indentation count, but those in code blocks don't; an index out of range returns the text unchanged; the nth checkbox always matches the nth task in the text.

The interface, keyboard, PDF, sharing and links need to be checked on a device.

## Header folders in the KXApp toolchain

KXApp's Swift toolchain for Linux renames header folders such as `os` and `dispatch` to `os_org` and `dispatch_org`, because iOS builds use the headers from Apple's SDK instead. When the tests run directly on Linux / WSL, the script finds these `*_org` folders, creates links with the original names in the test's temporary folder and adds `-Xcc -I`. The toolchain itself is not changed. Other Swift toolchains don't have these folders, so the script does nothing.
