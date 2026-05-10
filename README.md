# PT Seed Manager 🧲

> 针对 **ptchdbits.co** 的种子批量下载与 qBittorrent 自动管理工具集。
>
> 纯 `curl` + `Python` 方案，**无需浏览器环境**，轻量高效。

## 功能

| 功能 | 描述 |
|------|------|
| 🍪 自动登录 | Cookie 登录 + 验证码人工识别（唯一需要人工介入的步骤） |
| 📋 列表获取 | 自动获取用户已完成/做种种子列表（AJAX 接口，支持翻页） |
| ⬇️ 批量下载 | 按需下载 .torrent 文件，支持断点续下、进度追踪 |
| ➕ 自动添加 | 通过 qBittorrent Web API 批量添加，跳过校验直接做种 |

## 适用场景

- **种子丢失恢复**：qBittorrent 配置被清空（如 5/9 事件）后恢复 600+ 种子
- **扩容做种**：将未做种的已完成下载重新添加入库
- **批量迁移**：换机/换客户端时批量导出导入

## 快速开始

### 1. 获取 Cookie

```bash
# 下载登录页获取验证码参数
curl -s -c /tmp/pt_cookies.txt -o /tmp/pt_login.html \
  "https://ptchdbits.co/login.php"

# 提取 imagehash
IMAGEHASH=$(grep -oP 'imagehash=\K[a-f0-9]{32}' /tmp/pt_login.html)

# 下载验证码图片
curl -s -b /tmp/pt_cookies.txt \
  -o /tmp/pt_captcha.png \
  "https://ptchdbits.co/image.php?action=regimage&imagehash=$IMAGEHASH"

# 👀 查看 /tmp/pt_captcha.png，输入验证码（5位字母数字）
read -p "请输入验证码: " CAPTCHA

# 登录
curl -s -c /tmp/pt_cookies.txt -b /tmp/pt_cookies.txt -L \
  -d "username=你的用户名" \
  -d "password=你的密码" \
  -d "imagestring=$CAPTCHA" \
  -d "imagehash=$IMAGEHASH" \
  -d "logout=no&securelogin=yes&ssl=yes&trackerssl=yes" \
  "https://ptchdbits.co/takelogin.php" -o /dev/null

# 验证
curl -s -b /tmp/pt_cookies.txt "https://ptchdbits.co/index.php" | \
  grep -q "欢迎回来" && echo "✅ 登录成功" || echo "❌ 登录失败"
```

### 2. 获取已完成种子列表

```bash
curl -s -b /tmp/pt_cookies.txt \
  "https://ptchdbits.co/getusertorrentlistajax.php?userid=你的UID&type=completed" \
  -o /tmp/pt_completed_ajax.html

# 提取 ID
grep -oP 'details\.php\?id=\K\d+' /tmp/pt_completed_ajax.html | sort -u
```

### 3. 批量下载种子

```bash
python3 batch_dl.py \
  --cookie /tmp/pt_cookies.txt \
  --ajax-html /tmp/pt_completed_ajax.html \
  --output /tmp/pt_new_seeds \
  --target 50
```

### 4. 添加至 qBittorrent

```bash
bash qb_add.sh \
  --seed-dir /tmp/pt_new_seeds \
  --qb-url http://localhost:8080 \
  --qb-user admin \
  --qb-pass 你的密码 \
  --target 50
```

## 脚本说明

| 脚本 | 功能 | 依赖 |
|------|------|------|
| `pt_login.sh` | curl 登录 + 验证码 | curl, grep |
| `batch_dl.py` | 批量下载 .torrent 文件 | Python 3, curl |
| `qb_add.sh` | 批量添加至 qBittorrent | curl |
| `batch_full.sh` | 一键全流程 | 以上全部 |

## ⚠️ 注意事项

- **速率限制**：每下载 10 个种子自动暂停 2 秒，避免被 PT 站限速
- **Cookie 有效期**：约 30 天，过期需重新登录
- **qBittorrent 密码**：Docker 版 qBittorrent 可能会随机密码化，需注意备份
- **验证码**：PT 站验证码无法自动 OCR，必须人工查看

## 技术细节

- **下载端点**：`https://ptchdbits.co/download.php?id={torrent_id}`
- **AJAX 列表**：`getusertorrentlistajax.php?userid={uid}&type=completed`
- **登录 POST**：`takelogin.php`（参数：username, password, imagestring, imagehash）
- **qBittorrent API**：`/api/v2/torrents/add`（`skip_checking=true` 跳过校验）

## License

MIT
