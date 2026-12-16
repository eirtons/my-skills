---
name: nova-content-rewrite
description: 英文内容站 AI 文章改写、事实卡生成、修订提示词与质量门禁规范。Use when 新建或优化 ~/project 下的文章改写、科普生成、AI 提示词（Prompts）、原创度/数字/套话门禁（PublishGate / OriginalityGate / NumberCheck）、Reviser 修订闭环，或批量写稿后做质量巡检与去模板化。
---

# Nova Content Rewrite 规范

> **输出语言：本 skill 全程用中文回复**，可直接粘贴使用的英文 Prompt 模板、正则、字段名与命令保持原样。

本 skill 沉淀自 `newsflow`（单源改写 + 提示缓存）、`evnews`（多源综合 + 初代门禁）、`financewire`（事实卡隔离 + 量化门禁 + 2500 篇巡检实战）与 `touchline`（双轨供稿 + 单源上限 + 30×30 版式 + 3700 篇精洗实战）四代英文内容站经验。核心原则：**提示词不是孤立文案，而是“输入隔离 + 提示词积木 + 确定性门禁 + 针对性修订 + 批量巡检”五层闭环的接口契约。**

**边界约定**：广告位、法务五件套、Blade/SEO 实现归 `nova-laravel-starter`；AdSense 提审排查归 `nova-adsense-audit`；本 skill 只管内容生成/改写链路与文本质量。

按需查阅配套参考文档：
- 可直接复用的英文提示词模板：`references/prompt-templates.md`
- 门禁阈值基线、现代口癖词表与防误报正则：`references/gates-and-wordlists.md`

---

## 一、管线架构选型（先定形态，再写提示词）

| 维度 | 模式 A：原文直接改写（单源 / 多源合并） | 模式 B：事实卡隔离三段式（Extract → Write → Gate → Revise） |
|---|---|---|
| **代表项目** | `newsflow` / `evnews` | `financewire` |
| **适用场景** | 高频泛资讯、轻垂类、低 token 预算快跑 | YMYL（金融/医疗/法律）、多源新闻、高 AdSense 原创审核标准 |
| **核心机制** | 原文入 prompt，靠独立性规则 + 门禁 + Reviser 兜底 | 先抽取 ≤25 词原子事实并按 `seed` 打乱，**写稿与修订模型永远看不到原文和原标题** |
| **成本与风险** | 1 次主调用（缺字数时修 1 次）；易继承原文结构与措辞 | 2–3 次调用；从根源消灭抄袭与叙事结构照搬 |

**选型红线**：YMYL 站、或需要严控数字准确率与原创度的站点一律选**模式 B**；选**模式 A** 时严禁裸奔上线，必须配齐全套独立性约束、原创度门禁与 Reviser 闭环。

**时效与网关约定**：
- **防 Replicated Content 红线**：优先一手信源并结合代码计算的数据对比块；新 RSS 改写站只发布近 7 天事件，**严禁倒填历史发布日期**。
- **统一 AI 改写网关**：站点 AI 改写统一走自建 Magpie 网关 `https://magpie.h5devops.top`（路由组 `rewrite-default`，部署在 `webdeploy:/www/docker/magpie`，本地源码 `~/novacode/magpie-deploy`），旧网关 `aigw` 已停用。换网关迁移文件须写死目标值（更新脚本先 `migrate` 后 `optimize:clear`），`.env.example` 不要显式覆盖网关变量。

---

## 二、提示词四块积木与 Prompt Cache 铁律

### 0. Prompt Cache 边界（降本硬规则）

- 同站点、同任务类型的 `system` 消息必须**逐字节静态**，且建议拼到 **≥ 1024 tokens**（命中 OpenAI 自动缓存 / Anthropic `ephemeral` 断点，固定输入按半价计费）。
- **严禁**把随文章变化的变量（`target_words`、`min_words`、`layout_variant`、`structure`、`recent_titles`、`context`、`topic`）字符串拼接进 `system`。所有动态参数一律放入 `user` JSON payload，在 `system` 中用字段名引用（如 `"follow the layout_variant given in input"`）。
- `system` 只放「通用铁律 + 站点级静态插槽（领域编辑简报、合规禁用词表、所有版式变体的静态定义）」。

### 积木 1：领域编辑简报（垂类插槽）

按 5 字段配置垂类身份，避免全站所有行业用同一种“科技记者”腔调：
- `role`：资深编辑人设（切勿写 AI assistant）
- `reader`：目标美国读者的具体身份与阅读诉求
- `emphasize`：该领域必须保留并展开的核心事实/维度（3–4 条）
- `avoid`：该领域禁止出现的视角、推测或高危表述（如金融禁荐股、健康禁诊断、汽车禁混淆 EPA/WLTP 测试标准）
- `tone`：标题与正文语气

### 积木 2：事实诚信与防泄露（跨站通用铁律）

1. **零编造硬线**：禁止编造数字、日期、引语、人名、机构或事件；无依据的泛化 `"100%"` 一律禁用（改用 `in full / completely`）。科普虚构算例必须包在 `<aside class="example">…</aside>` 中与正文数字核对隔离。
2. **禁止第一人称实测/亲历**：禁用 `we / our team / our editors / I` + `tested / drove / analyzed / interviewed / measured`。
3. **去助手味 / 防指令泄露**：绝不出现 `fact sheet`、`provided/supplied data`、`the input`、`summary box`、`the analysis below` 等字眼；次要信息缺失直接省略，不要解释“资料未提供某细节”。
4. **去原站残留 & 处理源文矛盾**：不照搬 `we covered`、`our newsletter`、`subscribe`、`read more`；源文内部前后数字矛盾时采信正文主体表述，明显错误的单位直接省略，**绝不评论矛盾本身**。
5. **合规前置**：站点敏感词黑名单（`avoidTerms`）与 YMYL 红线直接写入 `system`，避免模型在补充背景时自发写出违禁词、付完 token 费才被门禁拦截。

### 积木 3：反 AI 味与反模板化

1. **骨架 × 版式互质/双射轮换**：
   - 新闻按事件类型预置多套 H2 骨架；科普/专题准备丰富 H2 骨架库（建议 ≥ 30 套）× 7–30 种 DOM 版式变体（如 `example_only`、`table_two_col`、`table_multi_col`、`subsection_example`、`step_ol_example`、`qa_table`、`checklist_matrix` 等），按 `seed` 取模互质或商偏移双射组合（30×30 = 900 篇零重复组合）。
   - **骨架 H2 严禁原样照抄**：提示词中写明骨架仅供叙事节奏参考，同时必须在确定性门禁中校验正文 `<h2>` 不得与骨架模板标题大小写归一化后完全一致。
2. **禁用“用力过猛的伪人味”指令**：
   - 严禁在提示词里强制每篇都写固定句式（如 `"One sentence fragment. Intentionally."`、`"(and this is the part most people overlook)"`、`"Here's the thing:"`、`my read is`）。单篇看似像人，跑上百篇后它们自身会变成最刺眼的 **AI 批量指纹**。
3. **封杀现代模型三大隐蔽口癖**（具体词表见 `references/gates-and-wordlists.md`）：
   - **防御性对冲**：`"That distinction matters"`、`"does not, by itself"`、`"should not be treated as"`、`"is only one part of"`、`"is not a promise that"`、`"The practical question is"`、句尾反射性 `"but it does not…"`；
   - **万能对比套句**：`"X and Y answer different questions / serve different purposes / measure different things"`（正文和 H2 都禁，要求直接说明各自实际作用）；
   - **自我引用式内链句**：`"{Site} has explained…"`、`"{Site}'s guide to…"`、`"as described in this guide to…"`、`"readers can also consider…"`（要求内链直接嵌在陈述事实的句子中，且仅链同主题）。
4. **标题、结构与篇幅防漂移**：
   - **标题多样性**：明确要求优先**直陈句标题**，限制 `"Topic: What/How…"` 冒号式与 `"How to…"`（实测可将冒号式从 42% 压到 5–13%）；禁止在 prompt 示例里反向示范套路标题。
   - **H2 禁模板前缀**：禁止 `"The short answer:"`、`"Quick overview:"`、`"What it is:"`、`"Key takeaways:"`。
   - **动态条数**：`key_points` / `faq` 必须明确 `2–5` 条（或 `3–5` 条）由内容决定、勿默认凑 4 条、勿复述 `dek`（否则模型 99% 固定输出 4 条）。
   - **篇幅下限缓冲**：模型实际只写到目标词数的 50–75%；`user` 中同时给 `target_words` 和 `min_words`（设为门禁最低词数 **+ 50** 余量）。
   - **共享参考页防串题**：多个科普选题共用同一官方参考页时，单靠写稿阶段劝阻无效，必须在**事实抽取阶段**传入当前文章 `topic`，并采用**平衡口径**（先抽与 `topic` 直接相关事实 → 再补读者必需背景规则 → 只跳过明显属其他主题段落 → 尽量 ≥10 条），兼顾贴题与抽取成功率。
   - **单源衍生硬上限（防“一鱼五十吃”踩 AdSense 红线）**：双轨专题规划器（Planner）必须统计每条 `reference_url` 在 `pending / queued / published` 中的累计使用次数并设硬上限（建议**同栏目 ≤ 2 篇、跨全站 ≤ 4 篇**），达上限的旧源直接剔除候选池、宁缺毋滥；避免快速冲量期把 1 篇源文反复衍生 30–50 篇同质长文触犯 Google Scaled Content Abuse。同时传给 Planner 的 `existing_titles` 必须按**最新倒序**取（勿按 id 升序只给最早 50 条），防止冷门栏目反复撞近期标题而停产。

### 积木 4：严格 JSON 契约、解析容错与 Reviser 闭环

1. **JSON 契约**：开启 `response_format: json_object`（替代脆弱的 `===TITLE===` 分隔符），并在提示词里写清**数组元素的键名结构**（如 `facts: [{"id", "claim", "attribution", "basis", "source_refs", "numbers"}]`），防止模型自造 `statement`/`fact`/`text` 别名。
2. **解析层 5 项必做容错**：
   - 剥离首尾 ` ```json ... ``` ` 代码块，失败时用 `/\{.*\}/s` 截取最外层 JSON 重解析；
   - `tags` 兼容模型偶发返回对象（`{"key": "sec/tag"}`），取首个字符串值，防止 `Array to string conversion`；
   - 正文 Markdown 链接 `[text](url)` 先转为 `<a href="url">text</a>`，再按 `context` 白名单剥离站外/幻觉链接（只留锚文本）；
   - `429` 限流冷却保护（如 15 分钟暂停派发）+ 写稿前/后拒答文本检测（先将弯撇号 `’` 统一为 `'` 再匹配）；
   - 记录 `input / cached / output` token 用量用于核算缓存命中率。
3. **Reviser 修订 4 铁律**：
   - 同样隔离原文；仅输入 `draft`、`issues`、事实/数据/内链；
   - 门禁每条可修 issue 须附**英文精确 `fix` 指令、具体命中的违规短语与目标数值**（如具体字符区间、触发拦截的套话/泄露词/模板 H2 原文、需补充的 `[[DATA:n]]`），绝不只丢一句笼统的“Remove boilerplate”；
   - 重合句必须**重写句式与因果顺序**，禁止原地换同义词；
   - **防偷懒砍稿但允许合理微调**：校验接受阈值用 `new_words >= max(min_words, floor(old_words * 0.90))`（**禁止硬写 `new_words >= old_words`**——实测 Reviser 按要求删除违禁短语或未核实数字导致比初稿少几个词时，硬写 `>=` 会整份丢弃合格修订，造成大面积误杀）。

---

## 三、配套门禁体系与防误报坑位

**门禁分层**：致命硬伤（叙事字数低于硬底线、缺 `<h2>`、缺合规来源、幻觉 `[[DATA:n]]` 编号）直接 `reject`；可修问题（重合率超标、未核实数字、标题/导语超长或撞车、套话/自我引用超标、漏引数据块、科普缺结构化元素、泄露词）判 `needs_revision` 交 Reviser 修订 1 次后全量重检。

**上线校验流程**：新站或新垂类首轮先开 `gate_mode = observe`（阈值类只记录不拦截），跑通 20–50 篇真实素材校准阈值后再切 `enforce`。

**4 个高频误报避坑**（具体正则与阈值见 `references/gates-and-wordlists.md`）：
1. **专名与法定定义**：机构全称、法规与法定定义词串（如 `FDIC $250,000 per depositor…`）会推高 5-gram 与最长公共片段 → 配领域 `exempt_phrases` 替换成单 token，最长公共串阈值用 **12 词**（而非 10 词）。
2. **引语豁免**：计算正文与原文重合前，剔除允许的原样引语，剥标签、解码 HTML 实体、统一弯直引号，并**容忍引语末尾标点差异**（`"discipline,"` vs `"discipline."`）。
3. **指令泄露误报**：`PROMPT_LEAK` 严禁匹配裸 `the input`（加密/技术文常规词）、裸 `supplied`（`"agencies supplied information"`）或裸 `material / listed`（制造/汽车高频词），必须带特定定语或介词短语结构。
4. **数字核对 `NumberCheck`**：豁免 `<aside class="example">`、专有编号术语（`401(k)`、`S&P 500`、车型/法案代号）；提取文本数字前先剔除完整日期，防止日期日号误放行虚假统计数；通用数字正则严禁吞入年份所有格尾引号（如 `2027’s` → `2027’`）；允许四舍五入（~1%）与常见单位换算（`0.25%` ↔ `25 bps`、`€30m` ↔ `€30 million`）。

---

## 四、批量写稿质量巡检 SOP

每新上线站点或每批量生成 **100–200 篇**后，执行一次 5 维度巡检：
1. **高频 4-gram 扫描**：统计正文前 30 个高频 4-gram，抓出模型新冒头的隐蔽口癖与模板内链句。
2. **标题与 H2 分布**：检查冒号式 `"X: Y"` 占比（目标 ≤ 20%）、`"How to…"` 占比、首词及 H2 开头是否集中。
3. **结构与要点分布**：检查 `key_points` / `faq` 条数是否僵化卡在单一数字、科普表格/示例/列表版式是否均衡。
4. **拒稿与跳过归因**：检查 Top 3 失败原因——若某规则短期集中误杀正常文章，优先排查门禁误报或抽取范围过窄，**严禁靠直接放宽整体原创阈值来凑通过率**。
5. **同源复读与配图审计**：
   - **同源衍生审计**：按 `section + 排序后的 reference_urls` 分组统计已发布专题，确认每组 **≤ 2 篇**（严防单源衍生数十篇灌水）；同步抽检共用参考页文章是否复读无关背景、站内 8-gram 自重复率；
   - **自动配图 4 项防雷**：(1) 中心 70% 区域亮度检测拦截纯黑夜空/剪影帧（防竖图裁切变纯黑方块）；(2) 并发拉图对 `source_url` 加原子下载锁、本地 LRU 回退加短时原子占位锁防同秒撞图；(3) 反合成/AI 假图过滤必须同时匹配 `tags + URL + 作者名`；(4) 图说使用主标签或中性场景描述，勿直接照抄文章标题。

**闭环治理原则**：发现新口癖后，同步更新「Prompt 禁用 + 门禁词表」；存量老稿按命中阈值筛选后批量重跑，且必须记录可回滚标记（新稿被门禁拒时自动恢复旧文上线状态，防止删减存量有效页面）。

---

## 五、存量项目改造核对清单

改造 `newsflow`、`evnews` 等已有改写站点时，按收益从高到低依次核对：
- [ ] **System/User 缓存拆分**：动态变量全部移入 `user` JSON，保持 `system` 静态且 ≥ 1024 tokens。
- [ ] **清除伪人味 & 补现代口癖禁用**：删掉强行碎片句/插入语指令，加入防御性对冲、万能对比句、自我引用禁令。
- [ ] **JSON 契约 + 解析容错**：升级结构化 JSON 输出，补代码块剥离、对象型 tag、Markdown 链接与弯撇号拒答检测。
- [ ] **骨架轮换 + 标题防套路**：新闻/科普按 `seed` 轮换 H2 骨架与版式，门禁禁止原样照抄模板 H2，传**最新倒序** `recent_titles` 并在提示词限制冒号式标题。
- [ ] **单源衍生硬上限**：双轨专题 Planner 强制单条参考 URL 同栏目 ≤ 2 篇、全站 ≤ 4 篇，杜绝同源批量洗稿。
- [ ] **门禁 + Reviser 闭环**：区分不可修与可修项，可修项带具体命中短语与英文 `fix` 目标值交给 Reviser 修订 1 次（接受阈值允许 ≤10% 合理删减且不低于 `min_words`）；接入 `PROMPT_LEAK` 防误报正则与 `OriginalityGate`。
