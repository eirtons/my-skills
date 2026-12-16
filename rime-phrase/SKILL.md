---
name: rime-phrase
description: 管理 Rime 输入法（Windows 小狼毫 Weasel / macOS 鼠须管 Squirrel）的自定义短语：新增、修改、删除、查询快速输入词条，并自动重新部署与实测候选词。当用户说“小狼毫新增快捷输入”“Rime 加个短语”“输入 xx 出来 yy”“修改/删除小狼毫自定义短语”“看看自定义短语有哪些”时使用。不用于调整皮肤、方案选单或词库语法模型配置。
---

# Rime 自定义短语管理

用于管理本机 Rime 输入法（以 Windows 小狼毫 Weasel 为主，兼容 macOS 鼠须管 Squirrel）的 `custom_phrase` 快速输入短语，覆盖查重、编辑、重新部署与真实引擎实测。中文简短回复，不要求用户自己记路径或命令。

## 默认规则

- **必须重新部署才能生效（强制）**：Rime 不会自动热加载 `custom_phrase.txt` 的改动。任何新增、修改或删除词条后，**必须立即执行输入法重新部署**（小狼毫 `WeaselDeployer.exe /deploy` / 鼠须管 `Squirrel --reload`）并核对部署完成；严禁只改文件不部署就回复完成。若自动部署失败，必须如实报告并提示用户在系统托盘右键输入法图标手动点击「重新部署」。
- **不创建备份文件**：直接编辑目标短语文件，不在目录中新建 `.bak` 备份，也不擅自删除已有历史备份。
- **原样保留词条文本**：严格保留用户指定的大小写、空格和符号（如 `magpie`、`Magpie`、`AGENTS.md`），不擅自改写。
- **Tab 分隔与编码规范**：
  - UTF-8（无 BOM），保留原文件换行符（通常为 LF）。
  - 数据必须写在 `# 此行之后不能写注释` 之后，数据区禁写注释。
  - 格式为 `词汇<Tab>编码` 或 `词汇<Tab>编码<Tab>权重`（权重越高越靠前，缺省按 `initial_quality: 99` 置顶）。
- **明确指令即授权**：明确的新增、修改或删除请求直接执行，不额外问“是否继续”。遇到同编码冲突、批量删除或意图不清时，再用交互提问确认。

## 流程

### 1. 定位配置目录与短语文件

#### Windows / WSL（小狼毫 Weasel）

从注册表读取用户数据目录与安装目录，不硬编码盘符：

```bash
reg.exe query "HKCU\Software\Rime\Weasel" /v RimeUserDir
reg.exe query "HKLM\SOFTWARE\WOW6432Node\Rime\Weasel" /v WeaselRoot 2>/dev/null || reg.exe query "HKLM\SOFTWARE\Rime\Weasel" /v WeaselRoot
```

- 未设置 `RimeUserDir` 时回退到 `%APPDATA%\Rime`。
- WSL 下将 Windows 路径转为 `/mnt/<drive>/...`（可用 `wslpath -u`）。

#### macOS（鼠须管 Squirrel）

- 用户目录：`~/Library/Rime`
- 重载命令：`"/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel" --reload`

#### 确定短语文件与活跃方案

1. 读取 `default.custom.yaml`（或 `default.yaml`）确认首个启用方案（如 `rime_ice`）。
2. 在 `<schema>.custom.yaml` / `<schema>.schema.yaml` 中查找 `custom_phrase/user_dict` 对应的 `.txt` 文件：
   - 全拼雾凇默认 `custom_phrase.txt`
   - 双拼方案多为 `custom_phrase_double.txt`

### 2. 查询、查重与冲突判断

读取目标短语文件（重点看 `# 此行之后不能写注释` 之后的数据行）：

- **查询**：按关键词或编码过滤展示匹配条目与行号。
- **新增前查重**：
  - `词汇` 与 `编码` 完全一致已存在：直接告知已存在，不重复写入。
  - 同一 `编码` 已有其他词汇：用交互提问确认是**覆盖原词条**还是**共存（并指定排序/权重）**。
  - 若 `编码` 是常用完整拼音（如 `wo`、`ma`、`shi`），提醒该编码放入 `custom_phrase` 后不会参与自造词，确认后再写或建议改用简码。
- **修改 / 删除**：先精准定位目标行再修改，不改动无关词条。

### 3. 编辑短语文件

- 使用精确替换或追加写入目标文件，确保列分隔符为真实 Tab（`\t`）而非空格。
- 写后快速校验末尾或变更行的字节表示（确认 `\t` 和换行符正常、无多余空字符）。

### 4. 重新部署输入法（必须执行）

> **重要**：新增、修改或删除短语后，**必须重新部署小狼毫/鼠须管才会生效**，禁止跳过此步。

#### Windows / WSL

执行小狼毫部署器（WSL 调用务必加 `< /dev/null` 防挂起）：

```bash
"<WeaselRoot_WSL>/WeaselDeployer.exe" /deploy < /dev/null
```

检查三项信号确认部署成功：
1. 退出码为 `0`。
2. `<RimeUserDir>/user.yaml` 中 `last_build_time` 已更新。
3. `%TEMP%\rime.weasel\` 下最新 `WARNING`/`ERROR` 日志无针对 `custom_phrase` 的报错。

若命令行部署失败，不可假称已生效，必须提示用户右键 Windows 托盘小狼毫图标点击「重新部署」。

#### macOS

```bash
"/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel" --reload
```

若重载失败，提示用户点击菜单栏鼠须管图标选择「重新部署」。

### 5. 实测验证

#### Windows / WSL（推荐）

调用本 Skill 同目录的 [scripts/verify_weasel.ps1](scripts/verify_weasel.ps1)，它会在 `%TEMP%` 创建独立临时目录，仅复制所需编译产物与配置文件（不触碰 `WeaselServer` 锁定的 `*.userdb`），通过本机 `rime.dll` 真实模拟按键并打印候选列表，结束后自动清理临时目录：

```bash
# 新增或修改后实测（校验目标词条出现在候选中）
ps_script=$(wslpath -w "<skill_dir>/scripts/verify_weasel.ps1")
powershell.exe -NoProfile -InputFormat None -ExecutionPolicy Bypass -File "$ps_script" -Code "mag" -Expect "magpie" < /dev/null

# 删除后实测（仅查看候选确认已移除，可加 -Forbid "旧词条"）
powershell.exe -NoProfile -InputFormat None -ExecutionPolicy Bypass -File "$ps_script" -Code "mag" -Forbid "magpie" < /dev/null
```

Windows PowerShell 直接运行时省略 `wslpath` 与 `< /dev/null`：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "<skill_dir>\scripts\verify_weasel.ps1" -Code "mag" -Expect "magpie"
```

可选参数：`-Schema "rime_ice"`（默认自动读取 `default.custom.yaml` 首个方案，找不到则回退 `rime_ice`）、`-UserDir`、`-WeaselRoot`。

> 注意：若方案启用了中英混排自动加空格滤镜（如 `cn_en_spacer`），实际输出的候选会在中英文之间自动加空格（如 `webdeploy部署平台` 输出为 `webdeploy 部署平台`），传 `-Expect` 时按实际输出校验即可。

#### macOS

检查 `~/Library/Rime/build/` 与 `~/Library/Logs/Squirrel*` 或 `/tmp/rime.squirrel.*` 日志确认重载无报错，并提示用户切回输入法试打编码确认。

## 回复要求

简短汇报：
1. 变更的文件路径与具体增删改内容（注明编码与词条）。
2. 重新部署结果（明确确认已重新部署生效；如失败则说明原因并提示手动重新部署）。
3. 实测结果（列出模拟输入编码后的实际候选排名）。
