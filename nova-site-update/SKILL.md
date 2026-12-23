---
name: nova-site-update
description: 经由 webdeploy（h5devops.top）的 site:list 与 site:update 命令规范触发托管站点的代码更新部署。用于“更新/部署某个已有站点”“push 后发布到线上”“切换站点分支并部署”或 /nova-site-update；快照首次导入用 nova-site-import，找站点/排查故障用 nova-site-debug，登记部署脚本/ProjectSeeder 用 nova-site-sync。
---

# Nova 站点规范更新部署

> 全程使用中文回复；代码、命令、域名与路径保持原样。

本 skill 用于给 `webdeploy`（`https://h5devops.top`）托管的站点触发**规范更新部署**：通过 `php artisan site:update`（旧别名 `ops:deploy`）复用后台 `WebsiteUpdateDeployer`（域名并发锁、活跃部署拦截、分支校验、建部署单、派发队列、跑更新脚本、清 CDN）。

## 红线与边界

- **触发前必须确认**：线上更新部署属变更操作。先向用户说明目标域名、分支与本次变更摘要，经用户当轮明确确认后再执行 `site:update`（当轮授权不跨轮）。
- **严禁绕过管控**：禁止使用 `site:debug --cmd` 在目标机手动跑 `git pull`、`php artisan`、`optimize` 或 `queue:restart` 替代上线流程（会跳过部署单/并发锁/CDN 清理，且容易写出 `root:root` 权限导致 PHP-FPM 500）。
- **必须以 `www` 用户执行**：`site:update` 入口已硬禁 `root`；在 `webdeploy`（`/www/wwwroot/h5devops.top`）上统一用 `su -s /bin/sh www -c '...'` 调用。
- **职责分工**：
  - 找站点 / 故障排查 / 看日志 / 查部署结果：改用 `nova-site-debug`（`site:list` / `site:debug`）；
  - 新站首次快照导入上线：改用 `nova-site-import`（`site:upload` / `site:maintenance`）；
  - 新站登记部署脚本 / 改脚本模板：改用 `nova-site-sync`（`site:sync-scripts`）；
  - 本 skill 只负责“已接入站点的规范更新部署”。

---

## 一、定位目标站点并核对归属（触发前必做）

在调用 `site:update` 之前，先用只读命令确认目标域名与当前本地仓库的归属关系（防止在 A 项目误部署 B 站点）：

- **用户已提供域名（最精确）**：直接跑 `site:debug --domain=<域名> --json`，核对返回的 `website.scripts_dir` / `website.project` 与当前仓库目录名或 `git remote` 仓库名一致；若不一致，立即拦下并让用户确认。
- **用户未提供域名（只进入项目源码目录）**：优先传当前仓库名、`scripts_dir` 或 `git remote` 地址跑 `site:list --project=<标识> --json` 反查未删除的托管实例（按 ID / `scripts_dir` / 名称 / 归一化仓库路径精确优先，无精确命中再模糊匹配）：
  ```bash
  cd /mnt/c && timeout 30 ssh.exe -n -o BatchMode=yes -o IdentityAgent=none -o ConnectTimeout=8 webdeploy \
    "su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:list --project=homeguide --json'" < /dev/null
  ```
  - **0 个命中**：说明未在 `webdeploy` 找到该项目的托管站点，向用户询问域名（或确认是否尚未接入 `nova-site-sync`）。
  - **1 个命中**：展示 `domain | server | environment | branch | status | deployed_at` 与本次变更摘要，仍需用户确认后再触发 `site:update`。
  - **≥ 2 个命中（多实例）**：**禁止自动挑一个，也禁止默认全发**。列出所有候选（含 `domain`、服务器/环境、分支、状态、上次部署时间，分支不一致时突出标出），用交互提问让用户明确选择单个或勾选多个目标（候选 > 5 个时改用正文列表让用户指定域名）；多选时逐个调 `site:update` 建独立部署单。
- **兼容旧版平台**：若线上尚无 `site:list` 命令，直接向用户询问目标域名，勿绕过 CLI 手写 `tinker` 查库。

---

## 二、触发更新部署

线上 `webdeploy` 目录为 `/www/wwwroot/h5devops.top`。

- **WSL 环境**（经 Windows `ssh.exe`，单行命令并加 `< /dev/null`）：
  ```bash
  cd /mnt/c && timeout 90 ssh.exe -n -o BatchMode=yes -o IdentityAgent=none -o ConnectTimeout=8 webdeploy \
    "su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:update --domain=example.com --json'" < /dev/null
  ```
  > 若 `webdeploy` 走 1Password SSH Agent 导致 `-o IdentityAgent=none` 认证失败，去掉 `-o IdentityAgent=none` 重试。
- **macOS / 原生 Linux**：
  ```bash
  timeout 90 ssh -n -o BatchMode=yes -o ConnectTimeout=8 webdeploy \
    "su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:update --domain=example.com --json'" < /dev/null
  ```

### 常用参数

- `--domain=<完整域名>`（必填）：支持自动归一化 URL（如 `https://example.com/`）。
- `--branch=<分支名>`（可选）：不传则沿用站点当前分支；传入不同分支时会校验远端是否存在并写回 `websites.branch`（有部署进行中时会自动拦截）。
- `--json`（可选）：以 JSON 输出 `deployment_id`、`website_id`、`domain`、`branch`、`status`、`server`。

> **前置检查**：若线上返回 `Command "site:update" is not defined`，说明 `webdeploy` 尚未部署最新版——停止并提示用户先在 `h5devops.top` 更新部署平台本身，禁止擅自在线上 `git pull`；可顺手只读调用 `site:debug --domain=<域名> --json` 汇报当前服务器与最近部署版本。

---

## 三、验收部署结果

`site:update` 仅负责入队并立即返回部署单 ID（如 `#9306`）。常规无依赖变更的更新约 15–60 秒完成；优先使用定时唤醒（勿用 shell `sleep` 死循环）间隔 30–45 秒复用 `site:debug` 查终态与尾部日志：

```bash
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:debug --deployment=<部署单ID> --log-lines=80 --json'
```

- 若状态仍为 `pending` / `running`，继续间隔查询；若失败，按 `nova-site-debug` 流程定位根因。
- **最小回归检查（用户要求回归或验收时按需执行）**：
  - 确认首页 `/` 返回 `HTTP 200`；若站点提供 `sitemap.xml`，可直接从中任取 1–2 个 URL 验 `200`（不耦合特定项目的业务路径，避免手写查库猜列名）；
  - 通过 `site:debug --cmd-b64` 核对应用日志时，**必须按本次部署单 `started_at` 时间戳切分**，只将部署之后的新增 `ERROR` / `Exception` 判为本次回归问题；
  - 队列进程、缓存目录权限等检查按站点实际项目类型执行。

---

## 四、汇报格式

1. **结果**：部署单 ID、站点域名、目标分支、当前状态（成功 / 队列中 / 失败）。
2. **关键证据**：部署日志尾部结论或失败原因（脱敏）。
3. **后续动作**：如有失败，给出下一步排查或修复建议。
