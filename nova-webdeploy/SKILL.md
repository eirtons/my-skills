---
name: nova-webdeploy
description: 为 ~/novacode/webdeploy 部署平台接入新项目或更新项目部署脚本：自动探测源项目特征、决定复用 laravel-general 或新建 deploy-scripts/<slug>/、更新 ProjectSeeder 及全部联动清理与守卫测试，并在容器内验收。Use when 用户要求「接入 webdeploy」「新增部署脚本」「加到 ProjectSeeder」「新项目接入部署平台」「更新 webdeploy 部署脚本」。Do not use for 业务站点日常开发（用 nova-laravel-starter）或 webdeploy 平台自身业务功能开发。
---

# Nova WebDeploy 项目接入与部署脚本

> 全程使用中文回复；代码、命令、标识符和文件路径保持原样。

本 skill 负责把业务站点接入 `~/novacode/webdeploy` 部署平台（或更新已有项目的部署脚本模板），并保证 `ProjectSeeder`、兜底清理脚本与架构守卫测试完全对齐。

**执行终点边界**：只修改本地 `~/novacode/webdeploy` 仓库并完成容器内验收，最后输出「提交推送 + 线上同步」命令清单。**严禁擅自 `git commit` / `git push`，严禁擅自 SSH 操作线上服务器。**

---

## 一、探测源项目特征

先读源项目事实，再决定模板方案，禁止凭记忆猜配置。默认源项目在 `~/project/<slug>`，部署平台在 `~/novacode/webdeploy`；路径不明确时先向用户确认。

读取源项目以下文件并整理特征清单：

1. **仓库信息**：`git remote -v` 与当前默认分支（如 `https://git.ainuoya.cn/h5-web/<slug>.git`、`master`）。
2. **环境模板**：`.env.example`（是否注释了 `DB_*`、是否含 `CLOUDFLARE_API_TOKEN`、`NOVA_PRESET_*`、自定义网关或密钥变量）。
3. **后端与后台依赖**：`composer.json`（PHP 版本、是否含 `inova/nova-admin`、`filament:upgrade` / `filament:assets`）。
4. **前端构建**：`package.json`、`package-lock.json`、`.gitignore`（确认是否需要 `npm ci && npm run build`，`public/build` 是否未入库）。
5. **存储与媒体**：`config/filesystems.php` 及视图/模型（是否依赖 `php artisan storage:link`、图库/上传目录是否在 `storage/app/public/` 下需在更新时保留）。
6. **定时任务与队列**：`routes/console.php`、`app/Jobs/`、`config/queue.php`（是否有定时任务、是否使用队列、是否已在 `routes/console.php` 内按需消费队列、任务超时与 `retry_after`）。
7. **初始化与预设**：`database/seeders/`、`config/nova-admin.php`、`site-presets.json`（首次 `migrate --seed` 行为、默认后台管理员初始化逻辑、是否启用 `site_presets`、是否有首建数据/图库快照、是否有 `sitemap:build` 等自定义命令）。

---

## 二、决定模板策略（复用优先）

### 1. 优先复用 `laravel-general`

同时满足以下条件时，**不要新建脚本目录**，直接在 `ProjectSeeder.php` 绑定 `'scripts_dir' => 'laravel-general'`：

- 无定时任务、无队列 worker；
- 无首建快照导入、无自定义收尾命令（如 `sitemap:build`）；
- 标准 `php artisan migrate --seed --force`、`storage:link` 和可选 Vite 构建即可完成首建与更新。

### 2. 需要定制 `deploy-scripts/<slug>/{create,update,delete}.sh`

任一条件不满足时新建专属脚本目录。动手前先读取 `~/novacode/webdeploy/deploy-scripts/laravel-general/` 与最近同类标杆（如带按需调度与快照的 `homeguide/`、带 `site_presets` 与 `filament:assets` 的 `tripready/`），沿用最新写法。

- **轻机高密度约束（强制）**：单台业务服务器高密度部署 30–40 站，**默认只配单条 `/etc/cron.d/<slug>-${DOMAIN//./_}` 执行 `php artisan schedule:run`**（由调度按需消费队列），不新开常驻 Supervisor worker。
- 仅当源项目强依赖常驻队列且无法改为按需调度时，**先提醒用户确认**再配置 Supervisor。
- 若存在待拍板项（项目中文展示名、复用或定制方案、是否接入快照导入/额外命令），在改文件前一次确认清楚。

---

## 三、webdeploy 脚本硬契约

### 1. 平台注入的环境变量（`DeployService` 经 0600 临时文件注入）

| 作用域 | 变量 |
|---|---|
| `create` / `update` / `delete` | `DOMAIN`、`WEBDEPLOY_DB_NAME`、`WEBDEPLOY_DB_USERNAME`、`WEBDEPLOY_DB_PASSWORD`、`CLOUDFLARE_API_TOKEN`、`PHP_FPM_SERVICE`、`SUPERVISORCTL` |
| `create` / `update` | `BRANCH`、`GIT_REPO`、`GIT_USERNAME`、`GIT_PASSWORD`、`GIT_ASKPASS` |
| 仅 `create` | `WEBDEPLOY_PRESET_*`（项目有 `site-presets.json` 且建站时选中） |

### 2. 10 条不可违反的硬规则

1. **成功标记**：`create.sh`、`update.sh`、`delete.sh` 成功结束前必须输出 `===WEBDEPLOY_SCRIPT_SUCCESS===`。
2. **Git 凭据安全**：统一设置 `export GIT_TERMINAL_PROMPT=0`，依赖注入的 `GIT_ASKPASS` 认证；**严禁**配置 `credential.helper` 或在 URL 中拼接 `$GIT_PASSWORD@`。
3. **Nginx 宝塔适配（`create.sh`）**：清理宝塔默认文件（`404.html`、`index.html`、`.htaccess`、解锁并删 `.user.ini`），将 Nginx vhost 的 `root` 指向 `$SITE_PATH/public`，注释 `error_page 404 /404.html;`，写入 Laravel `try_files` 伪静态并执行 `nginx -t && nginx -s reload`。
4. **数据库变量（`create.sh`）**：必须写入 `DB_DATABASE=$WEBDEPLOY_DB_NAME`、`DB_USERNAME=$WEBDEPLOY_DB_USERNAME`、`DB_PASSWORD=$WEBDEPLOY_DB_PASSWORD`（注意兼容 `.env.example` 中可能被注释的 `# DB_*` 行）。
5. **Cloudflare Token（`create.sh` & `update.sh`）**：非空时必须按精确行写入：
   ```bash
   echo "CLOUDFLARE_API_TOKEN=$CLOUDFLARE_API_TOKEN" >> .env
   ```
   且 `update.sh` 中写入位置**必须早于 `php artisan optimize:clear`**。
6. **建站预设转写（`create.sh`）**：项目支持 `site-presets.json` 时，把 `WEBDEPLOY_PRESET_<KEY>` 转写为 `NOVA_PRESET_<KEY>` 写入 `.env`，未选的不覆盖空默认值。
7. **默认管理员与数据边界**：`create.sh` 保留项目原有的默认管理员初始化逻辑（如 `NovaAdminSeeder` 默认 `nova / nova`），不要擅自覆写或破坏密码设置，并在完成日志中提醒修改默认密码。`update.sh` 只更新代码与结构，**严禁**重新导入快照、运行破坏性 `db:seed` 或覆盖线上稿件与图库。
8. **安全更新（`update.sh`）**：必须使用 `git fetch origin "refs/heads/$BRANCH"` 与 `git reset --hard FETCH_HEAD`（兼容浅克隆切分支）；`git clean -fd` **必须**带 `-e 'public/*.txt'`（保留站点验证文件），有上传/图库文件时同时保留 `-e storage/ -e public/storage`。
9. **前端构建、权限与进程**：需要构建前端时执行 `npm ci --no-audit --no-fund && npm run build`，完成后建议 `rm -rf node_modules` 节省轻机空间；迁移与缓存统一以 `www` 身份运行（或结束前完整 `chown -R www:www storage bootstrap/cache public`），并按需重载 `[ -n "${PHP_FPM_SERVICE:-}" ] && systemctl reload "$PHP_FPM_SERVICE" || true`。
10. **Cron 与 Supervisor 清理**：`/etc/cron.d/` 文件名**严禁含 `.`**（须将域名点号替换为 `_` 或 `-`，如 `/etc/cron.d/<slug>-${DOMAIN//./_}`）；`update.sh` 仅在 cron 文件缺失时补齐，不覆盖运维改动；`delete.sh` 必须删除对应 cron。若使用了 Supervisor，`delete.sh` 必须先 `signal KILL` + 删 conf + `$SUPERVISORCTL reread` + `$SUPERVISORCTL update`，**之后**再删 `/www/wwwlogs/supervisor/${DOMAIN}-*.log*`。

---

## 四、webdeploy 联动修改清单

逐项核对，缺一不可：

- [ ] **`database/seeders/ProjectSeeder.php`**：追加项目条目。同 `h5-web` 组仓库用 `+ Arr::only($projects[0], ['git_username', 'git_password'])` 复用凭据，不复制明文密码。
- [ ] **`deploy-scripts/<slug>/{create,update,delete}.sh`**（仅定制脚本时）：编写三段脚本。
- [ ] **`deploy-scripts/external-site/delete.sh`**（仅新增专属 cron 命名时）：同步追加该 cron 文件的 `rm -f` 兜底清理，防止宝塔补录站删除后残留失效任务。
- [ ] **`tests/Feature/ProjectSeederTest.php`**：新增断言，验证新项目的 `scripts_dir`、Git 凭据存在、三段脚本非空，以及定制脚本的核心行为与禁项（如 cron、不误删默认管理员密码逻辑、`update.sh` 不含快照/seed、无多余常驻队列等）。
- [ ] **`tests/Unit/DeployScriptCloudflareTokenTest.php`**（仅新建脚本目录时）：将 `<slug>` 按字母序加入 `$scripts` 数组。
- [ ] **`tests/Unit/DeployScriptDatabaseVariablesTest.php`**（仅新建且使用数据库的脚本目录时）：将 `<slug>` 按字母序加入 `$scripts` 数组。
- [ ] **`tests/Unit/DeployScriptDeleteTemplateTest.php`**（仅新建且包含 Supervisor 清理的脚本目录时）：将 `<slug>` 加入测试列表。

> 复用 `laravel-general` 时，仅需修改 `ProjectSeeder.php` 和 `ProjectSeederTest.php`。

---

## 五、容器内验收门禁

遵循 `~/novacode/webdeploy/AGENTS.md`：**严禁在宿主机直接执行 `php` / `composer` / `npm`**，所有后端命令必须进容器并带 `-u sail`。

在 `~/novacode/webdeploy` 依次执行并全部通过：

```bash
# 1. Bash 语法检查（新建或改动脚本时）
bash -n deploy-scripts/<slug>/create.sh deploy-scripts/<slug>/update.sh deploy-scripts/<slug>/delete.sh
# 若改动了 external-site/delete.sh 一并检查
bash -n deploy-scripts/external-site/delete.sh

# 2. PHPUnit 守卫测试与 Seeder 测试
docker compose exec -T -u sail laravel.test php artisan test \
  tests/Feature/ProjectSeederTest.php \
  tests/Unit/DeployScriptCloudflareTokenTest.php \
  tests/Unit/DeployScriptDatabaseVariablesTest.php \
  tests/Unit/DeployScriptDeleteTemplateTest.php \
  tests/Unit/Architecture/DeployScriptsInvariantTest.php

# 3. 改动 PHP 文件的 Pint 格式检查（按实际改动文件列表替换）
docker compose exec -T -u sail laravel.test vendor/bin/pint --test \
  database/seeders/ProjectSeeder.php \
  tests/Feature/ProjectSeederTest.php \
  tests/Unit/DeployScriptCloudflareTokenTest.php \
  tests/Unit/DeployScriptDatabaseVariablesTest.php
```

测试变红必须修根因，严禁放宽断言。

---

## 六、交付与线上同步清单

验收全绿后，向用户汇报：

1. **变更汇总**：改了哪些文件、是复用 `laravel-general` 还是定制脚本、关键差异（cron 命名、前端构建、建站预设、首建快照路径等）。
2. **上线操作清单**（由用户审核确认后执行，不代为 commit/push 或操作线上）：
   - **本地提交推送**：在 `~/novacode/webdeploy` 检查 `git diff` 后提交推送。
   - **更新线上 webdeploy**：在线上执行 `update.sh` 拉取最新代码。
   - **写入/同步项目表**：
     - 首次新增项目：`php artisan db:seed --class=ProjectSeeder --force`
     - 修改已有项目脚本：先预览 `php artisan deploy:sync-scripts`，核对无误后执行 `php artisan deploy:sync-scripts --force`
   - **同步建站预设**（仅项目启用 `site-presets.json` 时）：`php artisan projects:sync-site-presets`
