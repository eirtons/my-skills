---
name: nova-site-migrate
description: 将本地已采集/生成的 Laravel 内容站数据库与图片快照一键迁站上线到 webdeploy 托管的生产站点（免删 DNS、自动维护模式验收、两段 SFTP 上传、原子导入封存、回环实测与收尾清单）。用于“上线新站”“迁站导入”“本地快照上传生产”或 /nova-site-migrate；日常代码更新部署用 nova-site-deploy，纯接入部署脚本用 nova-sync-webdeploy，日常排障用 nova-ops-debug。
---

# Nova 站点迁站上线闭环

> 全程使用中文回复；代码、命令、域名与路径保持原样。

本 skill 把“**建好空站 → 开维护模式免删 DNS → 打包快照 → 中转上传 → 原子导入封存 → 回环实测 → 验收放开**”收敛成一条零漏步的标准上线流水线，适用于 `touchline`、`homeguide`、`evnews`、`financewire` 等所有由 `webdeploy`（`https://h5devops.top`）托管的 Laravel 内容站。

**边界原则**：
- 新站部署脚本登记与更新走 `nova-sync-webdeploy`；
- 已有站日常代码更新部署走 `nova-site-deploy`；
- 线上日常排障走 `nova-ops-debug`；
- 本 skill 负责**本地已有内容与图库的首次迁站上线**；
- **安全红线**：绝不泄露 `.env`、数据库密码、`SSH` 密码、`bt_panel_key` 或 `API Token`；覆盖非空库前必须停下确认。

---

## 一、前置体检（动手前一次核对）

1. **确认本地仓库干净且已推送**：
   - 检查目标业务站（默认 `~/project/<slug>`）`git status -s`、`git log -1 --oneline` 与 `origin/master` 同步；
   - 全库确认无历史硬编码域名残留（如 `CanonicalUrl`、`User-Agent`、`.env.example` 应读 `config('app.url')`）。
2. **确认 `webdeploy` 已建站且自动确保维护模式已开启（免删 DNS）**：
   - 经 `ops:debug --domain=<域名>` 查站点状态为 `running`、服务器活跃、目标目录 `/www/wwwroot/<域名>` 已部署最新提交；
   - **自动检测并在未开启时开启维护模式**：在 `webdeploy` 查 `websites.maintenance_enabled`（勿只手跑目标机 `artisan down`，以免平台【概览】状态与预览链接脱节）：
     ```bash
     cd /www/wwwroot/h5devops.top && php artisan tinker --execute='
     $w = App\Models\Website::where("domain", "<域名>")->where("status", "!=", "deleted")->firstOrFail();
     if (! $w->maintenance_enabled) {
         $secret = app(App\Services\WebsiteMaintenance::class)->enable($w);
         echo json_encode(["action" => "enabled", "preview_url" => "https://{$w->domain}/{$secret}"]);
     } else {
         echo json_encode(["action" => "already_enabled", "preview_url" => $w->maintenance_secret ? "https://{$w->domain}/{$w->maintenance_secret}" : null]);
     }'
     ```
     - 若返回 `enabled` 或 `already_enabled`，记下 `preview_url` 在最终回复中交给用户验收；**全程保持维护模式**，绝不擅自执行 `up` 或删改 DNS。

---

## 二、一键打包本地快照（仅数据库与版权图库，不含代码）

在本地业务站目录执行（排除运行态临时表与测试样图，生成 `SHA256SUMS`）：

```bash
TMP="$(mktemp -d)"
VERIFY="$(mktemp -d)"
trap 'rm -rf "$TMP" "$VERIFY"' EXIT

# 1. 表结构 + 业务数据（剔除临时表与历史日配额表）
docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" mysqldump -u"$MYSQL_USER" --single-transaction --no-data --default-character-set=utf8mb4 --set-gtid-purged=OFF --no-tablespaces "$MYSQL_DATABASE"' > "$TMP/site.sql"
docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" mysqldump -u"$MYSQL_USER" --single-transaction --quick --no-create-info --default-character-set=utf8mb4 --set-gtid-purged=OFF --no-tablespaces --ignore-table="${MYSQL_DATABASE}.cache" --ignore-table="${MYSQL_DATABASE}.cache_locks" --ignore-table="${MYSQL_DATABASE}.jobs" --ignore-table="${MYSQL_DATABASE}.failed_jobs" --ignore-table="${MYSQL_DATABASE}.job_batches" --ignore-table="${MYSQL_DATABASE}.sessions" --ignore-table="${MYSQL_DATABASE}.password_reset_tokens" --ignore-table="${MYSQL_DATABASE}.publication_days" "$MYSQL_DATABASE"' >> "$TMP/site.sql"

# 2. 按需在 SQL 末尾追加生产稳态配额（如 daily_limit=15、fast_fill=false、section_daily_cap=2）

# 3. 仅拷贝业务图库目录（如 football / stock），排除 qa/ 等测试目录
mkdir -p "$TMP/storage/app/public"
cp -a "storage/app/public/<图库目录>" "$TMP/storage/app/public/"

# 4. 生成 SHA256SUMS 并打包到 docs/（已 gitignore）
(cd "$TMP" && find site.sql "storage/app/public/<图库目录>" -type f | LC_ALL=C sort | xargs sha256sum > SHA256SUMS)
mkdir -p docs
tar -C "$TMP" -czf docs/site-snapshot.tar.gz site.sql SHA256SUMS "storage/app/public/<图库目录>"

# 5. 解压自验
tar --no-same-owner -xzf docs/site-snapshot.tar.gz -C "$VERIFY"
(cd "$VERIFY" && sha256sum --quiet -c SHA256SUMS)
```

---

## 三、两段安全中转上传（免逐台配 SSH 公钥）

1. **本机 → `webdeploy` 中转目录**（WSL 调 `scp.exe` 加 `< /dev/null` 与 `timeout`）：
   - 上传至 `webdeploy:/tmp/<domain>-snapshot.tar.gz`。
2. **`webdeploy` → 目标业务机**（自动 SFTP 原子写入 + 远端 SHA256 校验，成功后自动删掉 `webdeploy` 中转包）：
   ```bash
   cd /www/wwwroot/h5devops.top && php artisan ops:upload \
     --domain=<域名> \
     --from=/tmp/<domain>-snapshot.tar.gz \
     --to=/tmp/<domain>-snapshot.tar.gz \
     --delete-source
   ```
3. **境外极慢机兜底**：仅当直传与中转均超时时，提示用户用临时对象存储下载或从宝塔传至 `/tmp/`，随后继续第四步。

---

## 四、远程原子导入、库存封存与缓存刷新

经 `ops:debug --domain=<域名> --cmd-b64=...` 在目标机单次脚本完成：

1. **安全护栏**：确认目标库 `articles`（或主内容表）当前记录数为 `0`；非 `0` 立即中止并汇报。
2. **暂停定时任务**：临时移走 `/etc/cron.d/<slug>-${DOMAIN//./_}`（用 `trap` 保证异常自动恢复）。
3. **校验解压并导入**：`tar --no-same-owner` 解压 → `sha256sum --quiet -c SHA256SUMS` → 清空初始空表 → 导入 `site.sql`（读取 `.env` 数据库配置，严禁 echo）。
4. **拷贝图库并修权限**：拷入 `storage/app/public/` → `artisan storage:link --force` → `chown -R www:www storage bootstrap/cache public`。
5. **迁移与库存封存**：
   - `sudo -u www "$PHP_BIN" artisan migrate --force`
   - 若项目支持滴灌（如 `touchline`）：执行 `articles:stage-inventory --keep=<首日篇数>`（需**当天即解锁索引**时直接取 `主栏目数 × 2`，如 9 栏站留 `18` 篇；仅稳态铺量留 `15` 篇）
   - `optimize:clear` → `optimize` → `sitemap:build`
6. **恢复 cron 并清理临时包**：恢复 `/etc/cron.d/...`，删掉 `/tmp/<domain>-snapshot.tar.gz` 与解压临时目录（不留大包占盘）。

---

## 五、回环实测验收（不依赖公网 DNS）

通过 `curl --resolve <域名>:443:127.0.0.1 -k -sS` 完成维护态隔离 + 绕行预览双验证：

- **公网隔离确认**：不带 Cookie 请求 `https://<域名>/` 必须返回 **`503`**（确认 Googlebot 与公网访客抓不到半成品）；
- **绕行预览验收**：先 `curl -c /tmp/cj -L ... "https://<域名>/<secret>"` 获取绕行 Cookie，再带 `-b /tmp/cj` 核对：
  - 公开首页、栏目页、抽样文章详情页、WebP 配图：返回 **`200`**；
  - 抽样 `draft` 库存文章详情页：返回 **`404`**；
  - `/sitemap.xml` 与 `/admin/login`：返回 **`200`**（并核对 `<loc>` 数量与 `robots` meta）；
  - 验证完立即 `rm -f /tmp/cj`；
- 核对 `storage/logs/laravel.log` 无新增报错、cron 文件已恢复。

---

## 六、收尾必核 4 项清单（固定输出给用户）

每次上线完成后，固定附上以下 4 项让用户勾选确认：

1. **改默认管理员密码**：登录 `<域名>/admin/login`，立即修改导入的默认管理员密码（或换用新管理账号）；
2. **确认运行模式**：在「写稿设置」确认要**纯消耗库存（关「自动写稿」，零 AI 费）**还是**突发 + 库存混跑（开「自动写稿」，关「快速写稿」）**；
3. **打开开放索引**：到「发布设置」打开「运营确认可开放索引」（满每栏 ≥2 篇后 `/sitemap.xml` 与 `index,follow` 立即生效）；
4. **关闭维护模式正式上线**：用【概览】专属预览链接验收满意后，回到 **`webdeploy` 网站详情 → 【概览】 → 点击「关闭维护模式」**（自动恢复公网访问并清 Cloudflare 缓存），并确认 `www` 跳转与公网 `200`。
