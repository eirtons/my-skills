---
name: ssh-add-host
description: 旧版添加 SSH 主机入口。用户明确调用 /ssh-add-host 时使用；转交 ssh-hosts，以 1Password 为唯一数据源完成新增或迁移。列出、查找、选择及连接主机直接使用 ssh-hosts。
---

# 兼容入口

读取同一 Magpie Library 中的 `../ssh-hosts/SKILL.md`，按它完成本次请求。若路由未暴露相邻目录，通过 Magpie 技能目录查找 `ssh-hosts` 的实际源文件，不猜测电脑路径。

不再独立维护一套添加流程，不直接把新主机追加到主配置，不固定私钥路径或默认跳板主机。先保存或核对 1Password 条目，再生成本机连接配置。

如果 `ssh-hosts` 尚未分发，说明缺少该 Skill 并通过 Magpie 加载它；不能退回旧的双份维护方式。
