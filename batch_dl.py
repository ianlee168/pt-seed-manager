#!/usr/bin/env python3
"""batch_dl.py — 批量从 ptchdbits.co 下载 .torrent 种子文件

用法:
  python3 batch_dl.py --cookie /tmp/pt_cookies.txt \\
                       --ajax-html /tmp/pt_completed_ajax.html \\
                       --output /tmp/pt_new_seeds \\
                       --target 50

依赖: Python 3, curl
"""

import os
import re
import sys
import json
import time
import subprocess
import argparse

BASE_URL = "https://ptchdbits.co"

def parse_args():
    parser = argparse.ArgumentParser(description="PT种子批量下载工具")
    parser.add_argument("--cookie", required=True, help="PT站 Netscape Cookie 文件路径")
    parser.add_argument("--ajax-html", required=True, help="已完成种子 AJAX 页面 HTML 文件路径")
    parser.add_argument("--output", default="/tmp/pt_new_seeds", help="种子文件输出目录")
    parser.add_argument("--target", type=int, default=50, help="目标下载数量")
    return parser.parse_args()

def main():
    args = parse_args()
    os.makedirs(args.output, exist_ok=True)

    # 读取已完成页面
    with open(args.ajax_html) as f:
        html = f.read()

    # 解析种子 ID 和名称
    pattern = r'details\.php\?id=(\d+)[^"]*" title="([^"]+)"'
    matches = re.findall(pattern, html)
    print(f"📋 解析到 {len(matches)} 个种子记录", flush=True)

    # 跳过已下载的
    existing = set()
    for d in [args.output, "/tmp/pt_seeds_done/", "/tmp/pt_seeds/"]:
        if os.path.isdir(d):
            for fname in os.listdir(d):
                if fname.endswith(".torrent"):
                    existing.add(fname.replace(".torrent", ""))
    
    print(f"⏭️  已存在: {len(existing)} 个", flush=True)

    # 批量下载
    downloaded = 0
    failed = 0
    skipped = 0

    print(f"\n⬇️  开始下载 (目标: {args.target} 个)", flush=True)

    for tid, name in matches:
        if tid in existing:
            skipped += 1
            continue
        if downloaded >= args.target:
            break

        dest = os.path.join(args.output, f"{tid}.torrent")

        result = subprocess.run([
            "curl", "-s", "-b", args.cookie, "-L",
            "-o", dest,
            "-w", "%{http_code}",
            f"{BASE_URL}/download.php?id={tid}"
        ], capture_output=True, text=True, timeout=15)

        status = result.stdout.strip()
        file_size = os.path.getsize(dest) if os.path.isfile(dest) else 0

        if status == "200" and file_size > 100:
            downloaded += 1
            print(f"  [{downloaded:3d}/{args.target:3d}] ✅ {tid} — {name[:50]} ({file_size:,} bytes)", flush=True)
        else:
            failed += 1
            print(f"  [FAIL] ❌ {tid}: HTTP={status} size={file_size}B", flush=True)
            if os.path.isfile(dest):
                os.remove(dest)

        # 速率限制
        if downloaded % 10 == 0 and downloaded > 0 and downloaded < args.target:
            print(f"  --- ⏳ 暂停 2 秒防止限速 ---", flush=True)
            time.sleep(2)

    # 汇总
    print(f"\n{'='*40}", flush=True)
    print(f" 📊 下载汇总", flush=True)
    print(f"{'='*40}", flush=True)
    print(f"   ✅ 成功: {downloaded}", flush=True)
    print(f"   ⏭️  跳过: {skipped}", flush=True)
    print(f"   ❌ 失败: {failed}", flush=True)
    print(f"   📂 目录: {args.output}", flush=True)
    print(f"{'='*40}", flush=True)

    return 0 if downloaded > 0 else 1

if __name__ == "__main__":
    sys.exit(main())
