---
name: nova-admin-release
description: 发布 inova/nova-admin 或 inova/nova-rewrite 新版本并同步升级 Composer 宿主。用于“nova-admin 发版”“nova-rewrite 发版”“发版并同步宿主”“宿主同步到某版本”；普通开发或仅查版本不用。
---

# nova-admin / nova-rewrite 发版与宿主同步

## 定位核心包和宿主

- 在项目实际所在环境运行。Windows 使用 WSL 项目时，在对应 WSL 发行版内执行 Git、Python 和 Composer。根据用户指令或当前工作目录确定目标核心包 `<package>`（`inova/nova-admin` 或 `inova/nova-rewrite`；不明确时先询问），定位 `composer.json` 中 `name` 为 `<package>` 的核心仓库，读取各仓库自己的工作约定（如 `AGENTS.md`）。找不到或有多个候选才询问路径。
- 本机宿主扫描范围来自 `${XDG_CONFIG_HOME:-~/.config}/nova-admin-release/roots.txt`，每行一个绝对目录，支持 `~`、空格、空行和 `#` 注释。首次没有配置且用户未提供范围时，用交互工具询问目录并保存。用户明确要求长期加入时更新配置，已有配置先按本机约定备份。当次追加只传参数。
- 从本 skill 目录执行 `python3 scripts/hosts.py --package '<package>'`（默认 `inova/nova-admin`）；当次可重复追加 `--root '/绝对路径'`。逐行 JSON 包含路径、目标包名、`project_type`、依赖所在区段、约束和锁定版本。扫描递归跳过隐藏目录、vendor、node_modules 和子目录符号链接；需要扫描其中的项目可直接指定该项目为根。标准错误列出的不可读路径或损坏清单要在结果中注明范围，其他已发现宿主可继续处理。
- 用 `git rev-parse --show-toplevel` 确认每个候选的仓库归属，核对清单受 Git 管理；同一仓库多个清单合并为一次提交。检查宿主实际生效的 Composer repositories 和锁记录：`dist_type=path` 或实际将核心包映射至本地的 path 仓库为联调宿主，列出并保持其引用；`project_type=library` 且无 Git 跟踪 `composer.lock` 的下游扩展包（如发布 `inova/nova-admin` 时的 `inova/nova-rewrite`）仅维护最低兼容基线，日常 patch/minor 发布若未突破其兼容下限则保留原约束并单列说明，仅在跨 major 或需新基线时确认调整。其余偏离正式版的分支、别名或私有替代源须说明，不能擅自改轨。

## 根据实际改动提议版本，等待确认

1. 确认核心包的发布分支和上游，fetch 对应远端和 tags，核对远端 `refs/tags`。从本次发布线找最近可达的正式 `vX.Y.Z` 标签，同时检查远端是否已有相同或更高版本；历史分叉、标签冲突须先厘清。读取 `git status --short --branch`、`git log <tag>..HEAD`、`git diff <tag>`，并审阅涉及本次发布的未跟踪文件。判断以 API、配置、迁移和实际行为为准，提交标题只作线索；发布 `inova/nova-rewrite` 且改动涉及 `Wordlists` / `PublishGate` 等规则时，同步核对防误报单测与 `Wordlists::RULES_VERSION` 是否已按仓库约定更新。
2. 修复、内部优化或兼容性修正用 patch（`2.11.0 → 2.11.1`）；向后兼容的小功能用 minor（`2.11.0 → 2.12.0`）；需要宿主改调用方式的不兼容变更用 major（`2.11.0 → 3.0.0`）。多项变更取所需的最高级别。与上次发布内容相同则复用已发布 tag，转入补同步。用户明确要求同步已有版本时核对远端标签、提交和发布渠道，直接走宿主同步。
3. 对**每次新发版**，通过交互式提问工具给出「目标包 + 当前 tag → 建议 tag」、一两条具体改动和选择该级别的理由，列明拟包含的未提交改动及本次宿主范围。首项为确认建议版本（Recommended），另提供改版本或取消。即使用户预先给了版本号，也将核实后的版本交给用户确认。**收到明确确认后，才能修改发版文件、提交、创建 tag 或推送。** 用户取消即停止；等待或无回复不能视作同意。确认后若发布内容、基线或候选版本发生变化，重新提议。

## 发布核心包

- 按核心仓库惯例更新 `CHANGELOG.md`（若该仓库原本不设 CHANGELOG 如 `nova-rewrite`，则遵循原仓惯例不新建），运行该版本对应的测试（`vendor/bin/phpunit`）。检查待发布 diff，只暂存审核过的发布内容；排除其他工作和预先暂存的无关文件。确认远端分支可以快进到拟推送的提交，且其中全部待推提交均属于本次发布。
- 在验证过的提交上按仓库惯例创建确认的 tag。用 `git push --atomic <remote> HEAD:refs/heads/<branch> refs/tags/<tag>` 一并推送分支和这一个 tag。用 `git ls-remote` 读回核对分支和 tag 指向的提交（附注标签取 peeled SHA）。失败时保留现场，禁止强推、移动已发布 tag 或删除用户的修改。重试先核对本地和远端，已完成的步骤直接复用。
- 确认宿主所用的 Composer 源已能解析确切版本（例如 `composer show --all <package> <版本>`，使用新鲜缓存）。若索引尚未同步，限时重试并报告待同步版本；可从同一 tag 恢复。

## 同步宿主并逐仓验证

1. 先 fetch 并检查宿主发布分支、上游、工作区及暂存区。干净且仅落后可 `merge --ff-only` 后重新读取清单。有本地修改、分叉、无确定推送目标或夹带其他待推提交时，列为待处理，继续其他仓库。宿主已经锁定更高版本时保留并单列，避免旧发布重跑造成降级。
2. 使用宿主自己的 PHP 和 Composer 入口（含 Sail）。按项目约定更新 `require` 或 `require-dev` 中的最低版本，保留原约束风格。对常见的 `^X.Y.Z` 可先 `composer require '<package>:^X.Y.Z' --no-update`（在 `require-dev` 时加 `--dev`），随后 `composer update '<package>:X.Y.Z'` 精确锁定确认的版本。替换示例中的包名与版本号。只更新所需包；约束冲突则报告依赖链，不做全量升级。跨 major 时先核对破坏性变更和宿主适配需求，确认兼容后再推。
3. 执行 `composer validate`、升级 `inova/nova-admin` 后的 `php artisan nova-admin:doctor --strict`（含 `inova/nova-rewrite` 同步跑 `php artisan content:doctor --strict`，排查配置漂移与宿主重复代码清理）及仓库要求的全量验证。核对 `composer.lock` 的包版本、来源和 Git 引用与发布一致，审查 Composer scripts 产生的所有改动。只提交属于本次升级的文件，向宿主已核对的上游推送并读回提交 SHA。任何验证失败只记录该宿主原因和保留的本地改动，其余独立宿主继续。
4. 重跑先看远端是否已包含合规的约束、目标锁版本及引用；已满足即跳过。若上次仅推送失败，核对本地待推提交确实只有已验证的升级，再单独补推。最后报告核心包名、tag/SHA、已推送或已同步的宿主、联调/扩展包宿主、扫描遗漏及失败原因。保留原 tag，可用「`<package>` 同步宿主到 vX.Y.Z」补跑。
