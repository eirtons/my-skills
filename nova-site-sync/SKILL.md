---
name: nova-site-sync
description: 将 Laravel 业务站同步登记到 ~/novacode/webdeploy 部署平台并更新部署脚本（site:sync-scripts）与 ProjectSeeder。用于“接入 webdeploy”“新增/更新部署脚本”“加到 ProjectSeeder”或 /nova-site-sync；业务站开发用 nova-laravel-starter，日常代码更新用 nova-site-update，快照导入用 nova-site-import，排障用 nova-site-debug。
---

# Nova WebDeploy 项目接入与部署脚本

> 全程使用中文回复；代码、命令、标识符和文件路径保持原样。

本 skill 负责把业务站点接入 `~/novacode/webdeploy` 部署平台（或维护已有项目的部署脚本模板），并保证 `ProjectSeeder`、兜底清理脚本与架构守卫测试完全对齐。

**边界原则**：**项目登记、数据库写入、真实建站是三件独立的事**。仅要求方案或审查时保持只读；默认只修改本地 `~/novacode/webdeploy` 仓库并完成容器内验收，最后输出「提交推送 + 线上同步」清单。**未经当轮明确授权，严禁 `git commit` / `git push`、写线上数据库或操作服务器。**

---

## 一、探测源项目与平台现状

先读事实再动代码，禁止凭记忆猜配置。默认源项目在 `~/project/<slug>`，平台在 `~/novacode/webdeploy`；路径或名称不明确时只问未确定项。

1. **读两边 `AGENTS.md` 与 Git 状态**，确认工作区干净或明确已有改动范围。
2. **规范仓库与名称，并在平台查重**：
   - 从业务仓库 `origin` 确认地址，按平台格式把 `git@git.ainuoya.cn:h5-web/foo.git` 规范为 `https://git.ainuoya.cn/h5-web/foo.git`；默认分支取当前主分支（通常 `master`）。
   - 中文展示名从项目说明提取，沿用「中文名（foo）」风格。
   - 查平台 `database/seeders/ProjectSeeder.php` 与 `deploy-scripts/`，按仓库地址查重并核对目录是否共用：**已有项目做增量修改、不重复加条；只改本站时绝不动共用模板**。
3. **探测业务站运行特征**（忽略注释和纯开发命令）：
   - `.env.example`（是否注释 `DB_*`、是否有 `CLOUDFLARE_API_TOKEN`、`NOVA_PRESET_*` 或特需配置）；
   - `composer.json`（PHP 版本、是否含 `inova/nova-admin`、`filament:upgrade` / `filament:assets`）；
   - `package.json`、`package-lock.json`、`.gitignore`（是否需要安装前端依赖并构建，`public/build` 是否未入库）；
   - `config/filesystems.php` 及上传逻辑（是否依赖 `storage:link`，图库/上传目录是否在 `storage/app/public/` 需在更新时保留）；
   - `routes/console.php`、`app/Jobs/`、`config/queue.php`（是否有定时任务、队列消费方式、任务超时与 `retry_after`）；
   - `database/seeders/`、`config/nova-admin.php`、`site-presets.json` 及已有部署文档（首建数据是否随 Git 交付、是否启用 `site_presets`、默认管理员初始化、是否有额外 Artisan 命令如 `sitemap:build`）；
   - `app/`、`routes/` 与 `.env.example`（排查 `CanonicalUrl`、`User-Agent` 等是否硬编码了历史生产域名，须统一改读 `config('app.url')` 防止换域后全站 301 错跳或死循环）。

---

## 二、决定模板策略（复用优先）

### 1. 优先复用 `laravel-general`

同时满足以下条件时，**不要新建脚本目录**，直接在 `ProjectSeeder.php` 绑定 `'scripts_dir' => 'laravel-general'`（参考 `filmhub` / `toolbox`）：

- 无定时任务、无队列 worker；
- 无首建快照导入、无额外自定义 Artisan 命令；
- 标准 `php artisan migrate --seed --force`、`storage:link` 和可选 Vite 构建即可完成首建与更新。

### 2. 需要定制 `deploy-scripts/<slug>/{create,update,delete}.sh`

任一条件不满足时新建专属目录。先读 `deploy-scripts/laravel-general/` 与最近同类标杆（如按需参考 `tripready` 的主题预设、`homeguide` 的按需队列），沿用最新写法，但**避免把样本站的快照导入、初始化任务或密码设置误带入新站**。

- **轻机高密度约束（强制）**：单机部署 30–40 站，**默认只配单条 `www` 用户每分钟执行的 `/etc/cron.d/<slug>-${DOMAIN//./_}` 跑 `php artisan schedule:run`**（由调度按需消费队列），不新开常驻 Supervisor worker。
- **无人消费的异步任务**：若业务站派发了队列任务但 `routes/console.php` 未配置按需消费，**先向用户核实消费方式**；仅当强依赖常驻队列且经用户确认后，才配置 Supervisor。
- 若项目名称、模板路线或首建数据来源有歧义，在改文件前一次确认。

---

## 三、webdeploy 脚本硬契约

### 1. 平台注入的环境变量（`DeployService` 经 0600 临时文件注入）

| 作用域 | 变量 |
|---|---|
| `create` / `update` / `delete` | `DOMAIN`、`WEBDEPLOY_DB_NAME`、`WEBDEPLOY_DB_USERNAME`、`WEBDEPLOY_DB_PASSWORD`、`CLOUDFLARE_API_TOKEN`、`PHP_FPM_SERVICE`、`SUPERVISORCTL` |
| `create` / `update` | `BRANCH`、`GIT_REPO`、`GIT_USERNAME`、`GIT_PASSWORD`、`GIT_ASKPASS` |
| 仅 `create` | `WEBDEPLOY_PRESET_*`（项目有 `site-presets.json` 且建站时选中） |

### 2. 10 条不可违反的硬规则

新写脚本须对照平台 `app/Services/DeployService.php` 和 `tests/Unit/Architecture/DeployScriptsInvariantTest.php`：

1. **严格退出与成功标记**：三份脚本启用 `set -e`，校验域名与必要变量。关键命令逐行独立执行，失败立即退出。不要用 `&&` 串联关键步骤，左侧失败时 Bash 可能继续执行后续命令。仅在全部成功后输出 `===WEBDEPLOY_SCRIPT_SUCCESS===`。
2. **Git 凭据安全**：设置 `export GIT_TERMINAL_PROMPT=0`，统一走注入的 `GIT_ASKPASS` 认证；**严禁**写 `credential.helper` 或在 URL 中拼 `$GIT_PASSWORD@`。
3. **保护已有站点与宝塔 Nginx（`create.sh`）**：防在已有 `.env` / `.git` 上重跑首建；清理宝塔默认文件（`404.html`、`index.html`、`.htaccess`、解锁并删 `.user.ini`），将 Nginx `root` 指向 `$SITE_PATH/public`、注释 `error_page 404 /404.html;`、写 Laravel `try_files` 伪静态。先单独执行 `nginx -t`，通过后再另起一行执行 `nginx -s reload`。
4. **数据库变量（`create.sh`）**：必须写入 `DB_DATABASE=$WEBDEPLOY_DB_NAME`、`DB_USERNAME=$WEBDEPLOY_DB_USERNAME`、`DB_PASSWORD=$WEBDEPLOY_DB_PASSWORD`（兼容 `.env.example` 中可能被注释的 `# DB_*` 行）。
5. **Cloudflare Token（`create.sh` & `update.sh`）**：非空时必须按精确行写入：
   ```bash
   echo "CLOUDFLARE_API_TOKEN=$CLOUDFLARE_API_TOKEN" >> .env
   ```
   空值保留 `.env` 原配置；且 `update.sh` 的写入位置**必须早于 `php artisan optimize:clear`**。
6. **建站预设转写（`create.sh`）**：支持 `site-presets.json` 时，首次 seed 前把 `WEBDEPLOY_PRESET_<KEY>` 转写为 `NOVA_PRESET_<KEY>` 写入 `.env`，未选的不覆盖空默认值。
7. **默认管理员与首建快照（`create.sh`）**：保留项目原有默认管理员初始化逻辑，不擅自破坏密码逻辑，且**不要在部署脚本日志中输出默认账号、密码或修改密码提示**（结尾只输出 `✓ 站点部署完成: https://$DOMAIN` 与成功标记）。**仅在用户明确要求迁站时处理快照**，且必须校验完整性（如 `SHA256SUMS`）、拒绝非空库、导入成功后重命名标记已导入。
8. **安全更新（`update.sh`）**：按 `git fetch origin "refs/heads/$BRANCH"` 与 `git reset --hard FETCH_HEAD` 更新；`git clean -fd` **必须**排除 `-e 'public/*.txt'`（有图库/上传文件时同步排除 `-e storage/ -e public/storage`）；保留 `.env`、`APP_KEY`、线上稿件、图库与运营配置；迁移后再 `optimize:clear` 与重建缓存，**严禁**重放首建 seed、预设或快照。
9. **前端构建、权限与进程**：需要构建前端时先执行 `npm ci --no-audit --no-fund`，另起一行执行 `npm run build`，完成后建议 `rm -rf node_modules` 节省轻机磁盘；迁移与缓存统一以 `www` 身份运行（或结束前完整 `chown -R www:www storage bootstrap/cache public`），并按需重载 `[ -n "${PHP_FPM_SERVICE:-}" ] && systemctl reload "$PHP_FPM_SERVICE" || true`。当 `composer.json` 锁定特定 PHP 版本（如 `~8.2.0`）或前端使用 Vite 7+/8（要求 Node ≥ 20）时，`create.sh` 与 `update.sh` 须优先锁定对应宝塔 PHP 路径（如 `/www/server/php/82/bin/php` 并同步写入 cron），并在默认 Node `< 20` 时自动探测加载 nvm 高版本 Node。
10. **Cron 与 Supervisor 清理**：`/etc/cron.d/` 文件名**严禁含 `.`**（统一把点号替换为 `_` 或 `-`，如 `/etc/cron.d/<slug>-${DOMAIN//./_}`）；`update.sh` 仅在 cron 文件缺失时补齐，不覆盖运维调整；`delete.sh` 只清本站附属资源（目录和数据库由宝塔 API 删除）。若配了 Supervisor，`delete.sh` 须先 `signal KILL` + 删 conf + `$SUPERVISORCTL reread` + `$SUPERVISORCTL update`，**之后**再删 `/www/wwwlogs/supervisor/${DOMAIN}-*.log*`。

---

## 四、webdeploy 联动修改清单

逐项核对，缺一不可：

- [ ] **`database/seeders/ProjectSeeder.php`**：追加 `name`、`git_repository`、`type => 'laravel'`、`scripts_dir`。同 `h5-web` 组仓库用 `+ Arr::only($projects[0], ['git_username', 'git_password'])` 复用凭据；其他来源先核实凭据归属。保留原有读脚本与 `firstOrCreate` 逻辑，不复制或输出密钥。
- [ ] **`deploy-scripts/<slug>/{create,update,delete}.sh`**（仅定制脚本时）：编写三段脚本。
- [ ] **`deploy-scripts/external-site/delete.sh`**（仅新增专属 cron 命名时）：同步追加该 cron 路径的 `rm -f` 兜底清理，保持 `create.sh`、`delete.sh`、`external-site/delete.sh` 三处路径完全一致。
- [ ] **`tests/Feature/ProjectSeederTest.php`**：先写测试验证缺口再实现，断言目标项目的仓库唯一性、`scripts_dir`、凭据、三份脚本非空及关键行为/禁项（如 `update.sh` 不含快照/seed、未误删默认管理员密码逻辑、无多余常驻队列等）。复跑已满足的接入时避免重复加测试。
- [ ] **`tests/Unit/DeployScriptCloudflareTokenTest.php`**（仅新建脚本目录时）：将 `<slug>` 按字母序加入 `$scripts`。
- [ ] **`tests/Unit/DeployScriptDatabaseVariablesTest.php`**（仅新建且使用数据库的脚本目录时）：将 `<slug>` 按字母序加入 `$scripts`。
- [ ] **`tests/Unit/DeployScriptDeleteTemplateTest.php`**（仅新建且含 Supervisor 清理的脚本目录时）：将 `<slug>` 加入测试清单。

> 复用 `laravel-general` 时，只需修改 `ProjectSeeder.php` 与 `ProjectSeederTest.php`。

---

## 五、容器内验收门禁

遵循 `~/novacode/webdeploy/AGENTS.md`：**严禁宿主机直跑 `php` / `composer` / `npm`**，后端命令须进容器带 `-u sail`；**严禁实际执行部署脚本**，仅做语法检查。

在 `~/novacode/webdeploy` 依次执行并确认全绿：

```fish
# 1. 核对 Docker 上下文（确认为活跃引擎）
docker context show

# 2. 将 homeguide 替换为本次实际绑定的脚本目录。bash -n 每次只检查一个文件。
set scripts_dir homeguide
for script in deploy-scripts/$scripts_dir/{create,update,delete}.sh deploy-scripts/external-site/delete.sh
    bash -n "$script"; or exit 1
end

# 3. PHPUnit 全量脚本守卫与 Seeder 测试（涉及建站预设时追加 tests/Feature/SitePresetsTest.php）
docker compose exec -T -u sail laravel.test vendor/bin/phpunit \
  tests/Feature/ProjectSeederTest.php \
  tests/Unit/DeployScript*Test.php \
  tests/Unit/Architecture

# 4. 改动 PHP 文件的 Pint 格式检查（按实际改动文件列表替换）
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

1. **变更摘要**：选用的 `scripts_dir` 及依据、改动文件清单、验收结果与关键特性（cron 命名、前端构建、建站预设、首建快照路径等）。
2. **线上待生效步骤**（平台部署读数据库里的脚本字段，且平台 `update.sh` **不会**自动跑 `ProjectSeeder`；均须用户授权后分步执行）：
   - **本地提交推送**：在 `~/novacode/webdeploy` 审核 diff 后提交推送。
   - **更新线上平台代码**：在线上 `webdeploy` 执行 `update.sh`。
   - **写入或同步项目表**：
     - **新增项目**：执行 `php artisan db:seed --class=ProjectSeeder --force`（`firstOrCreate` 会补齐所有缺失项目，执行前先核实范围）。
     - **更新已有项目脚本**：重跑 `ProjectSeeder` 不会覆盖已有记录；先核实目标项目 `ID` 与库中 `scripts_dir`（改绑目录或元数据须另行处理），用 `php artisan site:sync-scripts --project=<ID>` 预览并核对后台定制，确认后执行 `php artisan site:sync-scripts --project=<ID> --force`，同步后再预览一次确认无差异。
   - **同步建站预设**（仅项目启用 `site-presets.json` 时）：核对业务仓库 `master` 已提交 `site-presets.json`，再执行 `php artisan projects:sync-site-presets --project=<ID>`（该命令会联网并写库）。
