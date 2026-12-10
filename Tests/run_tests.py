"""在 Linux 上直接跑速记本的测试，不用编译整个 App。

用法：python3 Tests/run_tests.py
      python Tests/run_tests.py --wsl Ubuntu   （在 Windows 上，转到 WSL 里跑）

1. 原生：把 NoteStore.swift、BridgeError.swift 和 NoteStoreTests.swift 拼在一起，用 swift 运行。
   测的都是正式代码本身（它们只用 Foundation）。
2. 网页：用 node 跑 Tests/js 里的测试（Markdown 渲染、任务清单勾选）。
"""

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def kxbuild_header_args(swift, temporary):
    """KXBuild 的 Swift 工具链把 os、dispatch 这些 Linux C 模块目录改名成 os_org、dispatch_org，
    好让 iOS 构建用 Apple SDK 的头文件。Linux 上的 Foundation 还要用它们，在临时目录里链回原名。"""
    if not sys.platform.startswith("linux"):
        return []
    try:
        info = json.loads(subprocess.check_output([swift, "-print-target-info"], text=True))
        resources = Path(info["paths"]["runtimeResourcePath"])
    except (OSError, subprocess.CalledProcessError, KeyError, ValueError):
        return []
    renamed = [p for p in resources.glob("*_org") if p.is_dir() and not (resources / p.name[:-4]).exists()]
    if not renamed:
        return []
    headers = Path(temporary) / "headers"
    headers.mkdir()
    for folder in renamed:
        (headers / folder.name[:-4]).symlink_to(folder, target_is_directory=True)
    # -w：不显示这些工具链头文件自己的 C 警告（和速记本的代码无关）
    return ["-Xcc", f"-I{headers}", "-Xcc", "-w"]


def run_swift(root):
    app = root / "MarkNote"
    files = [app / "Services/NoteStore.swift", app / "Bridge/BridgeError.swift", root / "Tests/NoteStoreTests.swift"]
    source = "\n".join(path.read_text(encoding="utf-8").replace("import Foundation\n", "") for path in files)
    swift = shutil.which("swift")
    if not swift:
        sys.exit("找不到 swift；请在装了 Swift 的 Linux 里运行，或在 Windows 上加 --wsl Ubuntu。")
    with tempfile.TemporaryDirectory(prefix="marknote-tests-") as temporary:
        path = Path(temporary) / "main.swift"
        path.write_text("import Foundation\n" + source, encoding="utf-8")
        print("── 原生：NoteStore", flush=True)
        return subprocess.call([swift, *kxbuild_header_args(swift, temporary), str(path)])


def run_node(root):
    node = shutil.which("node")
    if not node:
        print("── 网页：找不到 node，跳过")
        return 0
    print("── 网页：Markdown", flush=True)
    tests = sorted(str(p) for p in (root / "Tests/js").glob("*.test.js"))
    return subprocess.call([node, "--test", "--test-reporter=spec", *tests])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wsl", metavar="DISTRO")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    if args.wsl:
        mapped = subprocess.check_output(["wsl", "-d", args.wsl, "--exec", "wslpath", "-a", root.as_posix()], text=True).strip()
        script = 'cd "$1" && python3 Tests/run_tests.py'
        raise SystemExit(subprocess.call(["wsl", "-d", args.wsl, "--exec", "bash", "-lc", script, "--", mapped]))
    swift_code = run_swift(root)
    node_code = run_node(root)
    raise SystemExit(1 if swift_code or node_code else 0)


if __name__ == "__main__":
    main()
