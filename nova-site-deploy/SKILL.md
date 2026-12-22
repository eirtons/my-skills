---
name: nova-site-deploy
description: 经由 webdeploy（h5devops.top）的 ops:deploy 命令规范触发托管站点的更新部署。用于“更新/部署某个已有站点”“push 后发布到线上”“切换站点分支并部署”或 /nova-site-deploy；新站快照迁站导入用 nova-site-migrate，只读排查故障用 nova-ops-debug，接入部署脚本/ProjectSeeder 用 nova-sync-webdeploy。
---

# Nova 站点规范更新部署

> 全程使用中文回复；代码、命令、域名与路径保持原样。

本 skill 用于给 `webdeploy`（`https://h5devops.top`）托管的站点触发**规范更新部署**：通过 `php artisan ops:deploy` 复用后台 `WebsiteUpdateDeployer`（域名并发锁、活跃部署拦截、分支校验、建部署单、派发队列、跑更新脚本、清 CDN）。

## 红线与边界

- **触发前必须确认**：线上更新部署属变更操作。先向用户说明目标域名、分支与本次变更摘要，经用户当轮明确确认后再执行 `ops:deploy`（当轮授权不跨轮）。
- **严禁绕过管控**：禁止使用 `ops:debug --cmd` 在目标机手动跑 `git pull`、`php artisan`、`optimize` 或 `queue:restart` 替代上线流程（会跳过部署单/并发锁/CDN 清理，且容易写出 `root:root` 权限导致 PHP-FPM 500）。
- **必须以 `www` 用户执行**：`ops:deploy` 入口已硬禁 `root`；在 `webdeploy`（`/www/wwwroot/h5devops.top`）上统一用 `su -s /bin/sh www -c '...'` 调用。
- **职责分工**：
  - 故障排查 / 看日志 / 查部署结果：改用 `nova-ops-debug`（`ops:debug`）；
  - 新站首次快照迁站导入：改用 `nova-site-migrate`（`ops:upload`）；
  - 新站接入部署平台 / 改脚本模板：改用 `nova-sync-webdeploy`；
  - 本 skill 只负责“已接入站点的规范更新部署”。

---

## 一、触发更新部署

线上 `webdeploy` 目录为 `/www/wwwroot/h5devops.top`。

- **WSL 环境**（经 Windows `ssh.exe`，单行命令并加 `< /dev/null`）：
  ```bash
  cd /mnt/c && timeout 90 ssh.exe -n -o BatchMode=yes -o IdentityAgent=none -o ConnectTimeout=8 webdeploy \
    "su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan ops:deploy --domain=example.com'" < /dev/null
  ```
  > 若 `webdeploy` 走 1Password SSH Agent 导致 `-o IdentityAgent=none` 认证失败，去掉 `-o IdentityAgent=none` 重试。
- **macOS / 原生 Linux**：
  ```bash
  timeout 90 ssh -n -o BatchMode=yes -o ConnectTimeout=8 webdeploy \
    "su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan ops:deploy --domain=example.com'" < /dev/null
  ```

### 常用参数

- `--domain=<完整域名>`（必填）：支持自动归一化 URL（如 `https://example.com/`）。
- `--branch=<分支名>`（可选）：不传则沿用站点当前分支；传入不同分支时会校验远端是否存在并写回 `websites.branch`（有部署进行中时会自动拦截）。
- `--json`（可选）：以 JSON 输出 `deployment_id`、`website_id`、`domain`、`branch`、`status`、`server`。

> **前置检查**：若线上返回 `Command "ops:deploy" is not defined`，说明 `webdeploy` 尚未部署最新版——停止并提示用户先在 `h5devops.top` 更新部署平台本身，禁止擅自在线上 `git pull`。

---

## 二、验收部署结果

`ops:deploy` 仅负责入队并立即返回部署单 ID（如 `#9306`）。触发后复用 `ops:debug` 查终态与尾部日志：

```bash
su -s /bin/sh www -c 'cd /www/wwwroot/h5devops.top && /www/server/php/82/bin/php artisan ops:debug --deployment=<部署单ID> --log-lines=80'
```

- 确认状态成功且无报错后再向用户汇报；若失败，按 `nova-ops-debug` 流程定位根因。

---

## 三、汇报格式

1. **结果**：部署单 ID、站点域名、目标分支、当前状态（成功 / 队列中 / 失败）。
2. **关键证据**：部署日志尾部结论或失败原因（脱敏）。
3. **后续动作**：如有失败，给出下一步排查或修复建议。
