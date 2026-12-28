# Working on the skill library

## Where behavior lives

Each skill lives in `<skill-name>/SKILL.md`. The directory and YAML `name` use the same lowercase, hyphenated identifier. The `description` gives the agent its selection criteria, often including literal Chinese or English trigger phrases and exclusions. When changing when a skill applies, review both the description and the procedure. Preserve skill-specific frontmatter such as `allowed-tools` in `git-commit` and `argument-hint` in `code-polish`.

## Changes that cross skill boundaries

- **1Password and SSH.** `op-item` owns item lookup and mutation. `ssh-host` owns the server field conventions and derives local OpenSSH configuration from the same 1Password item. Review both skills when changing a server field or update procedure. The singular skill name `ssh-host` and plural generated directory and marker `ssh-hosts` are intentional compatibility details.
- **Laravel development and themes.** `nova-laravel-starter` covers ordinary site development, including single-theme sites. `nova-laravel-themes` applies when the user asks for themes or the target already has a multi-theme architecture. Keep that boundary consistent in both descriptions and procedures. `nova-adsense-audit` contains the site assessment and its report format.
- **WebDeploy site operations.** Keep the four lifecycle stages distinct and aligned with `webdeploy`'s `site:*` commands: `nova-site-sync` owns registering sites into `~/novacode/webdeploy` (`site:sync-scripts`, deploy scripts, `ProjectSeeder`, cleanup hooks, and guard tests); `nova-site-import` owns first-time snapshot import and atomic cutover (`site:maintenance` + `site:upload` + `site:debug`); `nova-site-update` owns routine code/branch updates (`site:list` + `site:update`); `nova-site-debug` owns finding sites and read-only troubleshooting (`site:list` + `site:debug`). Keep business site code rules in `nova-laravel-starter`.
- **Content rewriting.** `nova-content-rewrite/SKILL.md` describes pipeline selection and the revision cycle. Its `references/prompt-templates.md` holds the English prompts. Its `references/gates-and-wordlists.md` holds thresholds, word lists, regexes, and revision instructions. Check the corresponding reference when changing a prompt contract or a quality gate.
- **Matrix automation.** `nova-auto-task` owns ad-hoc triggers, status checks, lessons maintenance, and Orca existing-workspace schedule operations against `~/novacode/nova-auto-task` (`autotask`). Keep routine site coding in `nova-laravel-starter` and manual theme engineering in `nova-laravel-themes`.

## Commands and verification

The repository contains Markdown skill sources. Commands embedded in them run in the environment where the skill is used. For example, the build and test commands in `nova-laravel-starter/SKILL.md` verify a downstream Laravel application. This checkout has no build manifest, test runner, or CI workflow.

Use `git ls-files` to inventory the library. When reviewing an edit, check that the frontmatter still matches the procedure, resolve reference paths from the containing skill directory, and search sibling skills for any identifier or field whose meaning changed.

## 发布与同步（Magpie）

- 源码路径：Windows `C:\Users\luo\code\my-skills`，WSL `/mnt/c/Users/luo/code/my-skills`；远端 `git@github.com:eirtons/my-skills.git`。
- 只在本源码仓库修改，严禁直接修改 `C:\Users\luo\.config\magpie\library\skills\`。
- 修改、删除或重命名 skill 后，自动执行 `git commit && git push`（禁 AI 署名）；推送成功后立即同步并备份：
  - 修改：`magpie library skill update <name> && magpie github now`
  - 删除/重命名旧名：先 `magpie library skill update <old-name>` 让 Magpie 发现源已移除，再 `magpie library skill rm <old-name>`（或 `rm --gone --yes`）`&& magpie github now`
- 上述命令在 Windows 直接运行；WSL 中每处 `magpie` 均替换为 `/mnt/c/Users/luo/AppData/Local/Programs/magpie/magpie.exe`（加 `< /dev/null` 并套 `timeout`）。Magpie 界面右上角刷新图标仅刷新本地列表，不会拉取 GitHub。
- 新增 skill（含重命名后的新名）推送后，提示用户在 Magpie「发现」从 `eirtons/my-skills` 安装并勾选要启用的 agent。
