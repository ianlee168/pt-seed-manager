#!/bin/bash
# qb_add.sh — 批量添加 .torrent 文件至 qBittorrent
# 用法: bash qb_add.sh --seed-dir /tmp/pt_new_seeds --target 50

SEED_DIR="/tmp/pt_new_seeds"
QB_URL="http://localhost:8080"
QB_USER="admin"
QB_PASS=""
TARGET=100

# 解析参数
while [ $# -gt 0 ]; do
    case "$1" in
        --seed-dir) SEED_DIR="$2"; shift 2 ;;
        --qb-url) QB_URL="$2"; shift 2 ;;
        --qb-user) QB_USER="$2"; shift 2 ;;
        --qb-pass) QB_PASS="$2"; shift 2 ;;
        --target) TARGET="$2"; shift 2 ;;
        *) echo "未知参数: $1"; exit 1 ;;
    esac
done

if [ -z "$QB_PASS" ]; then
    read -sp "qBittorrent 密码: " QB_PASS
    echo
fi

echo "=== 登录 qBittorrent ==="
QB_COOKIE=$(mktemp)
HTTP_CODE=$(curl -s -c "$QB_COOKIE" \
  -d "username=$QB_USER&password=$QB_PASS" \
  -w "%{http_code}" \
  -o /dev/null \
  "$QB_URL/api/v2/auth/login")

if [ "$HTTP_CODE" != "200" ]; then
    echo "❌ qBittorrent 登录失败 (HTTP $HTTP_CODE)"
    rm -f "$QB_COOKIE"
    exit 1
fi
echo "✅ 登录成功"

# 获取当前种子数量
CURRENT=$(curl -s -b "$QB_COOKIE" "$QB_URL/api/v2/torrents/info" | \
  python3 -c "import sys,json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo "?")
echo "当前 qBittorrent 种子数: $CURRENT"

echo "=== 开始添加种子 ==="
ADDED=0
SKIPPED=0
FAILED=0

for f in "$SEED_DIR"/*.torrent; do
    [ "$ADDED" -ge "$TARGET" ] && break
    [ ! -f "$f" ] && continue

    NAME=$(basename "$f" .torrent)
    HTTP_CODE=$(curl -s -b "$QB_COOKIE" \
      -F "torrents=@$f" \
      -F "skip_checking=true" \
      -F "paused=false" \
      -w "%{http_code}" \
      -o /dev/null \
      "$QB_URL/api/v2/torrents/add")

    case "$HTTP_CODE" in
        200)
            ((ADDED++))
            echo -e "\r[$ADDED/$TARGET] ✅ $NAME"
            ;;
        409)
            ((SKIPPED++))
            echo -e "\r[SKIP] ⏭️ $NAME (已存在)"
            ;;
        *)
            ((FAILED++))
            echo -e "\r[FAIL] ❌ $NAME (HTTP $HTTP_CODE)"
            ;;
    esac
    sleep 0.3
done

echo -e "\n=== 汇总 ==="
echo "✅ 新增: $ADDED"
echo "⏭️  跳过: $SKIPPED"
echo "❌ 失败: $FAILED"

# 最终统计
FINAL=$(curl -s -b "$QB_COOKIE" "$QB_URL/api/v2/torrents/info" | \
  python3 -c "import sys,json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo "?")
echo "qBittorrent 最终种子数: $FINAL"

rm -f "$QB_COOKIE"
