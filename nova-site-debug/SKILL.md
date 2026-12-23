---
name: nova-site-debug
description: 经由 webdeploy（h5devops.top）的 site:list 与 site:debug 找站点并排查托管的生产业务机与站点故障。用于“建站/部署失败”“线上 500/打不开/白屏”“查线上日志/队列/采集停了”“查项目有哪些线上站点”或 /nova-site-debug；规范更新部署用 nova-site-update，快照导入用 nova-site-import，维护核心机 1Password/SSH 用 ssh-host，登记部署脚本用 nova-site-sync。
---

# Nova 生产站点与业务机远程排障

> 全程使用中文回复；代码、命令、域名与路径保持原样。

本 skill 是排查 `webdeploy`（`https://h5devops.top`）托管的 100+ 台业务机与生产站点的统一入口：本机只需连 `webdeploy` 一台主力机，通过 `php artisan site:list` 反查站点清单，再通过 `php artisan site:debug`（旧别名 `ops:debug`）查库定位并复用 `SshService` 远程执行只读排查命令。

## 红线与边界

- **不再逐台入 1Password / 发公钥**：属于 `webdeploy` 托管的业务机一律走本 skill，不要让用户去目标机粘贴 `authorized_keys`，也不要批量写入 1Password `/ssh-host`。
- **默认严格只读**：排查阶段只执行只读命令（看日志、查磁盘/内存/进程/nginx/PHP/supervisor/cron/配置）。
- **变更前必须确认**：凡涉及改线上文件、改配置、重启服务、重跑建站/更新部署、清数据等写操作，先汇报根因与修复方案，经用户当轮明确确认后再做；属代码缺陷的先改本地仓库再按流程上线，不直接手改线上源码。
- **绝不泄露凭据**：禁止读取或回显 `ssh_password`、`bt_panel_key`、`.env` 密钥、数据库密码或 API Token；核对 `.env` 时只检查键名存在性或对值脱敏。
- **单次合并取证**：`webdeploy` 主力机资源紧张，尽量把多条只读命令合并为单次 `--cmd-b64` 脚本执行，减少 SSH 往返。
- **必须以 `www` 用户执行 `site:list` / `site:debug`**：严禁以 `root` 在 `/www/wwwroot/h5devops.top` 直接运行 `php artisan`（否则午夜后首次写日志会建出 `root:root` 文件，导致 `www` 队列 worker 报 `Permission denied`）；统一用 `su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:debug ...'`。

---

## 一、连接 `webdeploy` 与调用 `site:list` / `site:debug`

线上 `webdeploy` 目录为 `/www/wwwroot/h5devops.top`。

- **WSL 环境**（默认经 Windows `ssh.exe`，务必用单行命令并附加 `< /dev/null`，避免跨 WSL/Windows 管道挂起）：
  ```bash
  cd /mnt/c && timeout 90 ssh.exe -n -o BatchMode=yes -o IdentityAgent=none -o ConnectTimeout=8 webdeploy '<单行远端命令>' < /dev/null
  ```
  > 若 `webdeploy` 走 1Password SSH Agent 导致 `-o IdentityAgent=none` 认证失败，去掉 `-o IdentityAgent=none` 重试；仍失败时如实报告连接阻碍。
- **macOS / 原生 Linux**：
  ```bash
  timeout 90 ssh -n -o BatchMode=yes -o ConnectTimeout=8 webdeploy '<单行远端命令>' < /dev/null
  ```

> **前置检查**：若线上返回 `Command "site:debug" is not defined`，说明 `webdeploy` 尚未部署该命令——立即停止并提示用户先将 `~/novacode/webdeploy` 的更新部署上线，禁止擅自在线上执行 `git pull` 或 `update.sh`。

### 第一步：先查 `webdeploy` 数据库现场（不连目标机，秒出）

未知域名先用 `site:list` 反查，已知定位线索则用 `site:debug` 三选一：

```bash
# 0. 只读反查项目 / 服务器下的未删除托管站点清单（不支持 --cmd/--cmd-b64）
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:list --project=homeguide --json'
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:list --server=us-01 --json'

# 1. 按域名（自动归一化 URL，优先未删除站点，返回服务器、目录与最近部署日志）
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:debug --domain=example.com --log-lines=100'

# 需要结构化解析时加 --json
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:debug --domain=example.com --json'

# 2. 按部署单 ID（建站/更新失败最精准）
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:debug --deployment=1234 --log-lines=150'

# 3. 按服务器 ID / 名称 / IP
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:debug --server=us-01 --json'
```

### 第二步：按需远程排查目标业务机（复用 `SshService`）

**统一优先使用 `--cmd-b64`**，在本机先对只读排查脚本做 Base64 编码，彻底规避多层 SSH 引号转义问题：

```bash
B64=$(printf '%s' "df -h; free -m; tail -n 80 '/www/wwwroot/example.com/storage/logs/laravel.log' 2>&1" | base64 -w 0)
cd /mnt/c && timeout 90 ssh.exe -n -o BatchMode=yes -o IdentityAgent=none -o ConnectTimeout=8 webdeploy \
  "su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan site:debug --domain=example.com --cmd-b64=$B64 --timeout=60'" < /dev/null
```

- 简单无引号单命令可直接 `--cmd='uptime; df -h'`。
- `--timeout` 默认 60 秒（允许 `1-300`），只读排查保持 30–60 秒，严禁跑 `tail -f` 或无限阻塞命令。
- 支持与 `--domain=`、`--deployment=`、`--server=` 任一选择器搭配使用。

---

## 二、常见故障排查套路

### 1. 建站 / 更新部署失败
1. 先跑 `site:debug --domain=<域名>` 或 `--deployment=<ID>`，直接拿到 `error_message` 与部署脚本尾部日志。
2. 若部署日志已明确指出根因（如依赖拉取失败、磁盘满、宝塔接口报错、迁移冲突），无需多余 SSH；
3. 若需核对目标机现场，单次 `--cmd-b64` 一次性检查：
   - 磁盘与内存：`df -h; free -m`
   - 站点目录与关键文件：`ls -la /www/wwwroot/<域名>`
   - 环境版本：`php -v | head -n 1; node -v 2>&1; composer --version 2>&1`
   - nginx 配置校验与错误日志：`nginx -t 2>&1; tail -n 40 /www/wwwlogs/<域名>.error.log 2>&1`

### 2. 线上站点 500 / 白屏 / 404 / 502
1. 先跑 `site:debug --domain=<域名> --json` 确认站点状态、`site_path`、所属项目与服务器。
2. 单次 `--cmd-b64` 拉取：
   - Laravel 最新日志：`tail -n 100 /www/wwwroot/<域名>/storage/logs/laravel.log 2>&1`
   - nginx 错误日志：`tail -n 60 /www/wwwlogs/<域名>.error.log 2>&1`
   - PHP-FPM 与目录权限：`ls -ld /www/wwwroot/<域名>/storage /www/wwwroot/<域名>/bootstrap/cache; ps aux | grep -E 'php-fpm|nginx' | grep -v grep | head -n 15`
   - 磁盘与 inode：`df -h / /www 2>/dev/null; df -i / /www 2>/dev/null`

### 3. 队列 / 定时任务 / 采集异常
1. 先跑 `site:debug --domain=<域名> --json` 定位站点与服务器。
2. 单次 `--cmd-b64` 核对：
   - 进程与守护状态：`supervisorctl status 2>&1; crontab -l 2>&1 | grep -i '<域名>' || true`
   - 站点日志与调度日志：`tail -n 100 /www/wwwroot/<域名>/storage/logs/laravel.log 2>&1`

---

## 三、汇报格式

排查完成后按以下顺序精简输出：

1. **结论**：1–2 句直指根因。
2. **现场证据**：站点域名、服务器名称/IP、部署单号（如有）、核心报错摘录（脱敏）。
3. **修复建议**：
   - 属代码/部署脚本问题：说明需要改哪个本地仓库文件；
   - 属线上运维操作：列出具体动作与影响面，询问用户确认后再执行。
