#!/bin/bash
# pt_login.sh — curl版PT站登录（含验证码人工识别）
# 用法: bash pt_login.sh
# 输出: /tmp/pt_cookies_final.txt

BASE_URL="https://ptchdbits.co"
COOKIE_FILE="/tmp/pt_cookies_final.txt"

echo "=== PT站 - curl版登录 ==="

# 参数
read -p "用户名 (默认: ianlee168): " PT_USER
PT_USER=${PT_USER:-ianlee168}
read -sp "密码: " PT_PASS
echo
PT_PASS=${PT_PASS:-r4e3w2q1}

# 获取登录页 + Cookie
echo "获取登录页..."
curl -s -c /tmp/pt_cookies_raw.txt -o /tmp/pt_login.html \
  "$BASE_URL/login.php"

# 提取 imagehash
IMAGEHASH=$(grep -oP 'imagehash=\K[a-f0-9]{32}' /tmp/pt_login.html)
if [ -z "$IMAGEHASH" ]; then
    echo "❌ 无法提取 imagehash"
    exit 1
fi
echo "imagehash: $IMAGEHASH"

# 下载验证码图片
echo "下载验证码..."
curl -s -b /tmp/pt_cookies_raw.txt \
  -o /tmp/pt_captcha.png \
  "$BASE_URL/image.php?action=regimage&imagehash=$IMAGEHASH"

echo "📷 验证码已保存至 /tmp/pt_captcha.png"
echo "请打开该图片查看（猫猫、猫咪、风景图片上的5位字母数字）"
read -p "输入验证码: " CAPTCHA

# 登录
echo "登录中..."
curl -s -c "$COOKIE_FILE" -b /tmp/pt_cookies_raw.txt -L \
  -d "username=$PT_USER" \
  -d "password=$PT_PASS" \
  -d "imagestring=$CAPTCHA" \
  -d "imagehash=$IMAGEHASH" \
  -d "logout=no&securelogin=yes&ssl=yes&trackerssl=yes" \
  "$BASE_URL/takelogin.php" \
  -o /tmp/pt_login_result.html

# 验证
if grep -q "欢迎回来\|logout\|\"$PT_USER\"" /tmp/pt_login_result.html 2>/dev/null; then
    echo "✅ 登录成功！Cookie 已保存至 $COOKIE_FILE"
    grep "c_secure" "$COOKIE_FILE" | awk '{print "  " $6, $7}'
else
    echo "❌ 登录失败。检查："
    echo "  1) 验证码是否正确"
    echo "  2) 用户名/密码"
    echo "  3) 查看 /tmp/pt_login_result.html"
    exit 1
fi
