#!/bin/bash
# batch_full.sh — PT种子批量下载全流程
# 一键执行：登录 → 获取列表 → 下载 → 添加至 qBittorrent
set -e

COOKIE_FILE="/tmp/pt_cookies.txt"
AJAX_FILE="/tmp/pt_completed_ajax.html"
SEED_DIR="/tmp/pt_new_seeds"
BASE_URL="https://ptchdbits.co"
QB_URL="http://localhost:8080"
TARGET=50

# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  PT Seed Manager — Batch Download v3.0 ${NC}"
echo -e "${GREEN}========================================${NC}"

# === Step 0: 配置 ===
read -p "PT站用户名 (默认: ianlee168): " PT_USER
PT_USER=${PT_USER:-ianlee168}
read -sp "PT站密码: " PT_PASS
echo
PT_PASS=${PT_PASS:-r4e3w2q1}
read -p "PT站用户ID (默认: 115323): " PT_UID
PT_UID=${PT_UID:-115323}
read -p "qBittorrent URL (默认: http://localhost:8080): " QB_URL
QB_URL=${QB_URL:-http://localhost:8080}
read -p "qBittorrent 用户名 (默认: admin): " QB_USER
QB_USER=${QB_USER:-admin}
read -sp "qBittorrent 密码: " QB_PASS
echo
QB_PASS=${QB_PASS:-r4e3w2q1}
read -p "下载数量 (默认: 50): " TARGET
TARGET=${TARGET:-50}

mkdir -p "$SEED_DIR"

# === Step 1: 登录 PT 站 ===
echo -e "\n${YELLOW}[1/4] 登录 PT 站...${NC}"

echo "获取登录页..."
curl -s -c "$COOKIE_FILE" -o /tmp/pt_login.html "$BASE_URL/login.php"

IMAGEHASH=$(grep -oP 'imagehash=\K[a-f0-9]{32}' /tmp/pt_login.html)
if [ -z "$IMAGEHASH" ]; then
    echo -e "${RED}❌ 无法获取 imagehash${NC}"
    exit 1
fi
echo "imagehash: $IMAGEHASH"

echo "下载验证码..."
curl -s -b "$COOKIE_FILE" -o /tmp/pt_captcha.png \
  "$BASE_URL/image.php?action=regimage&imagehash=$IMAGEHASH"
echo -e "${YELLOW}📷 验证码已保存至 /tmp/pt_captcha.png，请查看并输入${NC}"
read -p "验证码 (5位字母数字): " CAPTCHA

echo "登录中..."
curl -s -c "$COOKIE_FILE" -b "$COOKIE_FILE" -L \
  -d "username=$PT_USER&password=$PT_PASS&imagestring=$CAPTCHA&imagehash=$IMAGEHASH&logout=no&securelogin=yes&ssl=yes&trackerssl=yes" \
  "$BASE_URL/takelogin.php" -o /tmp/pt_login_result.html

if grep -q "欢迎回来\|logout\|我的" /tmp/pt_login_result.html 2>/dev/null; then
    echo -e "${GREEN}✅ 登录成功${NC}"
else
    echo -e "${RED}❌ 登录失败，请检查验证码或密码${NC}"
    exit 1
fi

# 保存最终 cookie (curl兼容格式)
cp "$COOKIE_FILE" /tmp/pt_cookies_final.txt
COOKIE_FILE="/tmp/pt_cookies_final.txt"

# === Step 2: 获取已完成种子列表 ===
echo -e "\n${YELLOW}[2/4] 获取已完成种子列表...${NC}"
echo "使用 AJAX 接口: getusertorrentlistajax (userid=$PT_UID, type=completed)"

# 先获取第一页，检查总页数
curl -s -b "$COOKIE_FILE" -o /tmp/pt_page1.html \
  "$BASE_URL/getusertorrentlistajax.php?userid=$PT_UID&type=completed&page=1"

TOTAL_PAGES=$(grep -oP 'pages="\K\d+' /tmp/pt_page1.html | head -1)
TOTAL_PAGES=${TOTAL_PAGES:-1}
echo "总页数: $TOTAL_PAGES"

# 翻页获取全部
> "$AJAX_FILE"
for page in $(seq 1 $TOTAL_PAGES); do
    echo -ne "\r  获取第 $page/$TOTAL_PAGES 页..."
    curl -s -b "$COOKIE_FILE" \
      "$BASE_URL/getusertorrentlistajax.php?userid=$PT_UID&type=completed&page=$page" \
      >> "$AJAX_FILE"
done
echo -e "\n${GREEN}✅ 已完成种子列表已获取${NC}"

# 提取ID数量
ID_COUNT=$(grep -oP 'details\.php\?id=\K\d+' "$AJAX_FILE" | sort -u | wc -l)
echo "共发现 $ID_COUNT 个种子"

# === Step 3: 批量下载 .torrent 文件 ===
echo -e "\n${YELLOW}[3/4] 批量下载种子文件...${NC}"

# 检查已下载
EXISTING=$(ls "$SEED_DIR"/*.torrent 2>/dev/null | wc -l)
echo "已有 $EXISTING 个已下载，目标再下 $TARGET 个"

python3 - "$COOKIE_FILE" "$AJAX_FILE" "$SEED_DIR" "$TARGET" << 'PYEOF'
import os, re, subprocess, sys, time

cookie, html_file, seed_dir, target = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])

with open(html_file) as f:
    html = f.read()

matches = re.findall(r'details\.php\?id=(\d+)[^"]*" title="([^"]+)"', html)
print(f"解析到 {len(matches)} 个种子记录")

existing = {f.replace('.torrent','') for f in os.listdir(seed_dir) if f.endswith('.torrent')}
downloaded = 0

for tid, name in matches[:]:
    if tid in existing:
        continue
    if downloaded >= target:
        break

    dest = f"{seed_dir}/{tid}.torrent"
    result = subprocess.run([
        "curl", "-s", "-b", cookie, "-L",
        "-o", dest, "-w", "%{http_code}",
        f"https://ptchdbits.co/download.php?id={tid}"
    ], capture_output=True, text=True, timeout=15)

    status = result.stdout.strip()
    fsize = os.path.getsize(dest) if os.path.isfile(dest) else 0

    if status == "200" and fsize > 100:
        downloaded += 1
        print(f"  [{downloaded:3d}] {tid} OK — {name[:50]}")
    else:
        if os.path.isfile(dest):
            os.remove(dest)
        print(f"  [FAIL] {tid}: HTTP={status} size={fsize}B")

    if downloaded % 10 == 0 and downloaded > 0:
        time.sleep(2)

print(f"\n本批次下载完成: {downloaded} 个种子")
PYEOF

# === Step 4: 添加至 qBittorrent ===
echo -e "\n${YELLOW}[4/4] 添加种子至 qBittorrent...${NC}"

echo "登录 qBittorrent..."
QB_COOKIE="/tmp/qb_cookies.txt"
curl -s -c "$QB_COOKIE" -d "username=$QB_USER&password=$QB_PASS" \
  "$QB_URL/api/v2/auth/login" > /dev/null

ADDED=0
for f in "$SEED_DIR"/*.torrent; do
    [ "$ADDED" -ge "$TARGET" ] && break
    [ ! -f "$f" ] && continue

    STATUS=$(curl -s -b "$QB_COOKIE" \
      -F "torrents=@$f" \
      -F "skip_checking=true" \
      -F "paused=false" \
      -w "%{http_code}" \
      -o /dev/null \
      "$QB_URL/api/v2/torrents/add")

    if [ "$STATUS" = "200" ]; then
        ((ADDED++))
        echo -ne "\r[+] $ADDED"
    elif [ "$STATUS" = "409" ]; then
        echo -ne "\r[-] $(basename $f) 已存在，跳过"
    else
        echo -ne "\r[?] $(basename $f) HTTP=$STATUS"
    fi
    sleep 0.3
done
echo

# === 汇总 ===
echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}  ✅ 完成！${NC}"
echo -e "  下载种子数: $ADDED"
echo -e "  种子目录:   $SEED_DIR"
echo -e "  qBittorrent: $QB_URL"
echo -e "${GREEN}========================================${NC}"
