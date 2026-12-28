---
name: nova-auto-task
description: 经由本地 ~/novacode/nova-auto-task 无痕沙箱引擎（autotask）临时触发业务站自动化新增主题/垂直领域、美区 RSS 选源备料、查看站点矩阵状态与维护 Orca 无分支定时任务。用于“给 gameplay/toolbox/newsflow 新增 N 套主题或领域”“临时加产几套主题”“跑一次美区选源备料”“查看自动化状态/经验库”“把新站点接入定时自动化”或 /nova-auto-task；日常手工开发用 nova-laravel-starter，手工多主题改造用 nova-laravel-themes。
---

# Nova 自动化矩阵站临时触发与运维

> 全程使用中文回复；命令、路径与 Commit 保持原样。

本 skill 对应本地工具仓 `~/novacode/nova-auto-task`（远端 `git@git.ainuoya.cn:h5-web/nova-auto-task.git`，入口软链 `~/.local/bin/autotask`），用于在不污染业务仓 Git 分支的前提下，临时触发任意已接入站点的全自动新增、批量加产、备料与状态检查。

## 红线与边界

- **零侵入边界**：严禁向 `inova/nova-admin` 或各业务站（`~/project/<site>`）写入 Playwright、色盘规划、选源脚本或 `auto-task-prompt.md`；一切自动化脚本、门禁夹具与经验库统一留在 `~/novacode/nova-auto-task`。
- **零分支隔离**：`autotask` 始终通过 `git clone --shared` 在 `~/.cache/autotask/sandboxes/` 瞬态运行并自动清理，严禁回退使用 `git worktree`。
- **定时调度边界**：Orca 定时任务统一以 `workspaceMode: existing` 挂在 `~/novacode/nova-auto-task` 现有 `master` 工作区，严禁使用 `new_per_run` 污染业务仓分支。
- **长任务异步执行**：单套真实开发耗时约 10–25 分钟（多套按套数线性递增），调用 `autotask run` / `autotask prep-feeds` 时使用后台任务等待完成通知，不要用 `sleep` 死循环轮询；清理临时进程严禁使用 `pkill -f`。

---

## 一、自然语言到命令映射（核心场景）

| 用户诉求示例 | 执行命令 |
|---|---|
| 查看全部站点规模与近期运行记录 | `autotask status` |
| 给游戏站临时新增 1 套主题 | `autotask run gameplay` |
| 给游戏站批量新增 3 套不撞色主题 | `autotask run gameplay -n 3` |
| 按指定风格/方向新增（如暗黑机甲/厨房换算） | `autotask run gameplay --hint "暗黑工业机甲风"` |
| 给工具站临时新增 1~N 个垂直领域 | `autotask run toolbox [-n N]` |
| 给资讯站从成品库领 1 个领域并新增配套主题 | `autotask run newsflow` |
| 执行一次美区 RSS 选源备料（仅入成品库） | `autotask prep-feeds` |
| 仅验证无痕沙箱 + 盘点 + 4 视口无容器门禁（不写代码、不推送） | `autotask run <site> --dry-run` |
| 仅查看资讯站成品源库当前库存 | `autotask prep-feeds --dry-run` |

> 提示：`-n N`（`N > 1`）时，`autotask` 会先一次性统筹 `N` 张色盘与母题互斥的设计卡，再逐套完成编码、4 视口干净态/广告态门禁、4 维 8 分异构盲审并逐套独立推送。

---

## 二、临时触发执行流程

1. **前置核对**：
   - 先确认目标站点目录 `~/project/<site>` 存在且已接入 `~/novacode/nova-auto-task/sites/<site>/`；若尚未接入，先告知用户当前仅支持 `gameplay`、`toolbox`、`newsflow`（可先跑 `autotask status` 展示可接入的多预设站点）。
   - 若用户要求临时新增但未说清站点或套数，先简短确认；已明确站点（及可选套数/风格偏好）则直接执行。
   - 若涉及 `newsflow` 开发，先快速检查 `autotask prep-feeds --dry-run` 确认成品库存 `ready_count > 0`；库存为 0 时提示先跑 `autotask prep-feeds`。
2. **后台启动并等待结果**：
   - 使用 WSL Fish 登录环境（保证加载 Node 24 与全套禁遥测环境变量）直接执行对应 `autotask` 命令；如遇到 `SKIP_ALREADY_RUNNING` 或全局锁占用提示，如实告知当前有任务在跑，勿强杀正在正常执行的任务。
   - 失败时不要擅自放宽测试或强推，检查 `~/.cache/autotask/logs/` 最新日志与 `~/.cache/autotask/failed/*.patch`。
3. **质量进化与经验库维护**：
   - 每次过闸与 4 维 8 分异构盲审后，引擎会自动将跨批次避坑/提质经验去重沉淀至 `~/novacode/nova-auto-task/sites/<site>/lessons.md`（滚动保留最近 20 条）。
   - 当用户口头反馈“某类主题/领域以后不要这样做”或要求增删规范时，直接编辑对应站点的 `sites/<site>/lessons.md`。

---

## 三、查看与调整 Orca 定时任务

当用户询问“有哪些定时任务 / 改执行时间 / 给新站加定时”时，调用 `orca-cli` skill（使用 `timeout 20 orca-ide ... < /dev/null`）：

- **查看定时**：`timeout 20 orca-ide automations list --json < /dev/null`
- **新增定时**：必须绑定 `~/novacode/nova-auto-task` 的现有工作树（`--workspace "id:<repoId>::\\wsl.localhost\Ubuntu\home\luoxg\novacode\nova-auto-task"`），`--provider antigravity --extra-agent-args="--effort low" --timezone Asia/Shanghai`，prompt 仅要求执行对应 `autotask` 命令并回报 JSON 摘要。

---

## 四、汇报格式

任务结束后简明输出：
1. **结果**：站点、状态（`PASS` / `DRY_RUN_PASS` / `SKIP` / `FAIL`）、新增主题/领域名与 Commit 哈希。
2. **质量与耗时**：4 维盲审得分（视觉/布局/实用/移动端）与总耗时。
3. **异常留档**（仅失败时）：根因摘要、日志路径与 `.patch` 补丁路径。
