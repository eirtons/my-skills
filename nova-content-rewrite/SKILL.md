---
name: nova-content-rewrite
description: 英文内容站 AI 改写、事实卡、修订提示词与质量门禁规范。用于 ~/project 下文章改写、Prompts、PublishGate/OriginalityGate/NumberCheck 与质量巡检。
---

# Nova Content Rewrite 规范

> **输出语言：本 skill 全程用中文回复**，可直接粘贴使用的英文 Prompt 模板、正则、字段名与命令保持原样。

本 skill 沉淀自 `newsflow`（单源改写 + 提示缓存）、`evnews`（多源综合 + 独立核查 + SOP 准入与动态篇幅去模具试点）、`financewire`（事实卡隔离 + 量化门禁 + 2500 篇巡检实战）、`homeguide`（多栏家具双轨）与 `touchline`（单源上限 + 3700 篇精洗实战）五代英文内容站经验，并融合《AI 辅助新闻改编与 SEO 内容生产 SOP》反 Scaled Content Abuse 治理准则。核心原则：**提示词不是孤立文案，而是“准入淘汰 + 输入隔离 + 意图驱动多形态 + 确定性门禁 + 信息增量终审 + 针对性修订 + 巡检复盘”闭环的接口契约。**

**边界约定**：广告位、法务五件套、Blade/SEO 实现归 `nova-laravel-starter`；AdSense 提审排查归 `nova-adsense-audit`；本 skill 只管内容生成/改写链路与文本质量。

按需查阅配套参考文档：
- 可直接复用的英文提示词模板：`references/prompt-templates.md`
- 门禁阈值基线、现代口癖词表与防误报正则：`references/gates-and-wordlists.md`

---

## 一、管线架构选型与准入红线（先判价值，再写稿）

### 1. 准入筛选与信息增量红线（反 Scaled Content Abuse）

不要把抓到的每条新闻都默认写成独立 SEO 页面，也**不要把 9 步人工 SOP 原样全自动串行跑日常稿**（token 成本涨 4–6 倍，且 AI 自称“已核实”不等于真实核实）。在 `FactExtractor` 同一次调用中零增量成本完成准入评估：

- **前置素材词数与综合源解耦**：启用动态篇幅后，前置素材字数门槛须同步从 `600` 降为 **`350`**（防止 450–550 词高密度快讯/官方公告未进 AI 就被误杀）；综合新闻媒体源必须 `lock_category = false`（让 AI 按二级栏目准确归类，严禁把综合源锁死在单一栏目）。
- **`EXTRACT` 区分“超栏目”与“低分/淘汰”，并隔离官方补强（`enrichment`）规则与条数**：仅当主题不属于任何允许栏目或无实质内容时才置 `section: null`；属于栏目但分低时保留匹配 `section` 与真实 `selection_score / decision`（防止日志全部吞成 `out_of_scope` 失明）。含具体事件/技术/政策数据的客观单源新闻按 `65–79` 正常抽事实卡，交后端补证（官方页 / FRED / SEC / 规格库）后再终判“单源无增量是否跳过”，不要让 `EXTRACT` 在看不到后端数据前盲目提前 `skip`。新闻官方补强调用传 `minFacts: 2, maxFacts: 8`（独立科普仍维持 `>= 8`）且日志 `stage` 记为 `enrichment`（不与主选题 `evidence` 混淆），提示词必须**显式要求跳过 selection screen**、**明确告知官方参考页（DOE/EPA/IIHS 等）不会点名新闻中的具体品牌/车型或突发事件**，按新闻所属**技术类别**抽 **2–6 条（上限 8 条）**机制/标准/法规背景并要求每条 `claim` 独立改写（不连抄 6+ 普通词），既防止仅 2–7 条高度相关官方事实被误杀或因“未提车企名”判 `skip` 归零，也防止一次灌入 20–30 条离题条款撑爆词数门槛。
- **100 分准入评分（6 维度）**：主题相关性 15 / 事件明确度 15 / 来源可靠性 25 / 搜索意图 15 / 可增信息价值 20 / 时效窗口 10。
  - **< 65 分或 `decision = skip`**：直接跳过，不进入写稿；
  - **65–79 分（需补齐薄弱项）**：单一二手来源若未能补到官方参考页、外部统计数据（如 FRED/SEC/车型规格库）或第二独立来源，**直接跳过不做独立 SEO 页面**；
  - **80–100 分**：优先制作；
  - **一票否决**：纯单一二手观点/评论柱状稿、无明确事实支撑或高风险未核实指控，一律不做独立页。
- **有效增量 vs 伪增量**：
  - ✅ 有效增量：官方原文/政策条款、可追溯统计数据与口径、必要历史/制度背景、多方利益相关者回应、带条件与边界的影响分析、实用核查/时间线；
  - ❌ 伪增量（严禁靠此凑字数）：把原文拆更多 H2、换同义词、重复解释同一影响、加无来源“专家认为”、堆泛泛行业背景、用“可能/预计”包装猜测。
- **五类信息严格区分**：事实卡每条标注 `kind`：`fact`（已确认事实）/ `official_action`（官方动作）/ `statement`（当事方说法）/ `viewpoint`（媒体或作者观点）/ `data`（实测数据），写稿与终审严禁把当事方说法或观点包装成客观事实。

### 2. 管线形态选型

| 维度 | 模式 A：原文直接改写（单源 / 多源合并） | 模式 B：事实卡隔离 + 独立终审（Extract/Screen → Write → Gate → Verify → Revise） |
|---|---|---|
| **代表项目** | `newsflow` | `evnews` / `financewire` / `homeguide` |
| **适用场景** | 高频泛资讯、轻垂类、低 token 预算快跑 | YMYL（金融/医疗/法律）、多源新闻、高 AdSense 原创与去同质化标准 |
| **核心机制** | 原文入 prompt，靠独立性规则 + 门禁 + Reviser 兜底 | 先筛选并抽取原子事实打乱，**写稿与修订模型永远看不到原文和原标题**，过规则门禁后再由独立 `VERIFY` 核查事实与信息增量 |
| **成本与风险** | 1 次主调用；易继承原文结构与措辞 | 2–3 次调用；从根源消灭抄袭、单源注水与叙事结构照搬 |

**选型红线**：YMYL 站、或需要严控数字准确率与反 AI 同质化的站点一律选**模式 B**；选**模式 A** 时严禁裸奔上线，必须配齐全套独立性约束、原创度门禁与 Reviser 闭环。

**时效与网关约定**：
- **防 Replicated Content 红线**：优先一手信源并结合代码计算的数据对比块；新 RSS 改写站只发布近 7 天事件，**严禁倒填历史发布日期**。
- **统一 AI 改写网关**：站点 AI 改写统一走自建 Magpie 网关 `https://magpie.h5devops.top`（路由组 `rewrite-default`，部署在 `webdeploy:/www/docker/magpie`，本地源码 `~/novacode/magpie-deploy`），旧网关 `aigw` 已停用。多站并行运营时，建议按站点在网关配置差异化模型路由或温度，避免跨站共用同一默认模型嗓音。换网关迁移文件须写死目标值（更新脚本先 `migrate` 后 `optimize:clear`），`.env.example` 不要显式覆盖网关变量。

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
3. **去助手味 / 防指令泄露**：绝不出现 `fact sheet`、`provided/supplied data`、`supplied here`、`provided here`、`the input`、`summary box`、`the analysis below` 等字眼；次要信息缺失直接省略，不要解释“资料未提供某细节”。
4. **去原站残留 & 处理源文矛盾**：不照搬 `we covered`、`our newsletter`、`subscribe`、`read more`；源文内部前后数字矛盾时采信正文主体表述，明显错误的单位直接省略，**绝不评论矛盾本身**。
5. **合规前置**：站点敏感词黑名单（`avoidTerms`）与 YMYL 红线直接写入 `system`，避免模型在补充背景时自发写出违禁词、付完 token 费才被门禁拦截。

### 积木 3：反 AI 味与反模板化（根治跨站同质化）

1. **按搜索意图驱动文章形态（严禁跨站共用同一套 7 版式模具与全站强制三件套）**：
   - 废弃把 `example_only / table_two_col / ... / checklist_matrix` 7 套固定版式原封不动复制到所有站的做法，也**严禁强迫每篇文章都输出 `short_answer / quick_answer` + `<table>/<aside>` + `faq`**（连看 20 篇或跨站比对会暴露明显工业模板指纹）。
   - 按 SOP 5 类主搜索意图（`news / impact / comparison / how_to / explainer`）选择垂类原生文章形态（科普 Writer 必须透传 `EXTRACT` 判出的 `search_intent`）：
     - `news`（倒金字塔新闻简析）：直入 5W1H 与影响，允许干净散文（不强求表/例框、`short_answer` 可 `null`、`faq` 可 `[]`）；
     - `impact`（影响与权衡分析）：重在机制、适用边界与核查，可选列表/摘要/FAQ；
     - `comparison`（规格/方案对比）：**仅当具备多实体结构化数据（`$specCount >= 2`）时才强制走 `spec_comparison`（必含定制列头 `<table>`）**；无结构化规格的概念对比回落 `impact_analysis`（表格可选，严防模型无数据硬凑无关表格）；
     - `how_to`（实操/核查指南）：`<ol>` / `<ul>` 融入正文对应小节，**严禁在最后一节追加复述前文定义与结论的“总结清单”**；
     - `explainer`（原理解读）：按需组合 `<h3>` 拆解、精简表或事实支撑的 `<aside class="example">`。
   - **骨架 H2 严禁原样照抄、快讯专属大纲与节数硬裁剪**：提示词中写明 `structure` 仅供叙事角度参考，门禁校验正文 `<h2>` 不得与骨架模板标题大小写归一化后完全一致；**`inverted_brief` 快讯必须使用专属 2–3 节新闻原生倒金字塔角度大纲（建议 5 套互不雷同轮换），严禁错套科普指南的对比/定义骨架**；科普/指南在无结构化规格（`$specCount === 0`）且 `<= 22` 条事实时，骨架硬裁剪至最多 3 节，仅 `>= 23` 条事实或 `$specCount >= 2` 才允许 4 节，彻底消灭第 4 节沦为“复读总结节”；正文与所有形态遵守**“一次原则”**（术语定义全篇只讲一次，通用核查建议最多一次，禁跨段复述同一车速/费率/版本清单）。
2. **动态篇幅（打破固定 1000+ 词硬凑注水）**：
   - **增量优先于篇幅**：严禁把只有 8–22 条纯文本事实（`$specCount === 0`）的素材强逼模型拉长到 900–1300 词（6 轮生产实测证明：无规格硬拉千字必然诱发 4–7 次跨段车轱辘复读与律师腔注水）。
   - **分层篇幅基线**（`user` 中 `min_words` 设门禁底线 **+ 50** 余量；同步清理 Planner 提示词里残留的 `"1000-word article"` 为 `"focused 600–900-word article"`；防薄页全局硬底线 `MIN_WORDS` 可设为 `400`，科普/指南在 `wordBudget()` 独立守住 `550–900` 词）：
     - `news`（`inverted_brief`）：**按主新闻事实数（`primaryFactCount`）而非被官方补强膨胀后的总事实数定档**——`<14` 事实 `min 400 / target 520 / revisable 300`，`>=14` 事实 `min 500 / target 650 / revisable 350`（确保紧凑新闻简讯不靠注水凑字数且合理初稿有修订机会，绝不对新闻要求 900 词）；
     - 无结构化规格（`$specCount === 0`）的 `impact / how_to / explainer / comparison`：`<15` 事实 `550/700`（`revisable 400`）、`15–22` 事实 `650/800`、`>=23` 事实 `700/900`；
     - 仅带真实多实体规格/数据块（`$specCount >= 2`）才上 `min 800–900 / target 1000–1150`。
3. **自然段落节奏 & 禁用“用力过猛的伪人味”**：
   - 允许段落按信息密度在 **1–5 句**间自然起伏，不强锁每段 2–4 句工整方块；
   - 严禁在提示词里强制每篇都写固定句式（如 `"One sentence fragment. Intentionally."`、`"(and this is the part most people overlook)"`、`"Here's the thing:"`、`my read is`）。单篇看似像人，跑上百篇后它们自身会变成最刺眼的 **AI 批量指纹**。
4. **封杀空洞开场白、模糊归因与现代模型隐蔽口癖**（具体词表见 `references/gates-and-wordlists.md`）：
   - **空洞开场白（SOP 9.1）**：禁止导语与首段以 `"In recent years"`、`"A major development"`、`"In the rapidly evolving"`、`"When it comes to"` 开头；
   - **模糊无来源归因（SOP 9.2）**：禁止 `"experts say"`、`"analysts believe"`、`"industry insiders say"`、`"observers note"`；
   - **AI 律师腔缺料元评论与二手报告元引用（阈值直接设 `1`）**：封杀 `"the reported details do not specify"`、`"the available report identifies... but does not"`、`"it does not establish"`、`"the cited information describes"`（初稿出现 1 处即拦截清理，绝不设阈值 2 留到修订后才炸）；在 Writer 与 Reviser 提示词中附 1–2 组简短“禁写 -> 正面改写”示范（如将 `"it does not establish commercial approval"` 改为正面陈述当前许可适用范围），防止修订时把一条否定元评论改写为另一条；同时**排查并清洗 Planner / Writer 自己拼入 `reader_question` 的 `"supplied data"` / `"provided references"`**，杜绝上游自伤诱发 `PROMPT_LEAK`；
   - **防御性对冲（含复数变体）**：`"That distinction matters"`、`"do(es) not, by itself/themselves"`、`"say(s) nothing, by itself/themselves"`、`"should not be treated as"`、`"is only one part of"`、`"is not a promise that"`、`"The practical question is"`、句尾反射性 `"but it does not…"`；
   - **万能对比套句（含夹词变体）**：`"answer/serve/measure different (\w+){0,2} questions/purposes/things"`（如 `"answer different planning questions"`，正文和 H2 都禁，要求直接说明各自实际作用）；
   - **自我引用式内链句**：`"{Site} has explained…"`、`"{Site}'s guide to…"`、`"as described in this guide to…"`、`"readers can also consider…"`（要求内链直接嵌在陈述事实的句子中，且仅链同主题）。
5. **标题、要点与单源衍生防漂移**：
   - **标题多样性**：明确要求优先**直陈句标题**，限制 `"Topic: What/How…"` 冒号式与 `"How to…"`（实测可将冒号式从 42% 压到 5–13%）；禁止在 prompt 示例里反向示范套路标题。
   - **H2 禁模板前缀**：禁止 `"The short answer:"`、`"Quick overview:"`、`"What it is:"`、`"Key takeaways:"`。
   - **动态条数**：`key_points` / `faq` 必须随文体和内容决定（新闻/影响分析允许 `faq = []`），勿默认凑 4 条、勿复述 `dek`。
   - **共享参考页防串题**：多个科普选题共用同一官方参考页时，单靠写稿阶段劝阻无效，必须在**事实抽取阶段**传入当前文章 `topic`，并采用**平衡口径**（先抽与 `topic` 直接相关事实 → 再补读者必需背景规则 → 只跳过明显属其他主题段落 → 尽量 ≥10 条），兼顾贴题与抽取成功率。
   - **单源衍生硬上限（防“一鱼五十吃”踩 AdSense 红线）**：双轨专题规划器（Planner）必须统计每条 `reference_url` 在 `pending / queued / published` 中的累计使用次数并设硬上限（建议**同栏目 ≤ 2–3 篇、跨全站 ≤ 4 篇**），达上限的旧源直接剔除候选池、宁缺毋滥；避免快速冲量期把 1 篇源文反复衍生 30–50 篇同质长文触犯 Google Scaled Content Abuse。同时传给 Planner 的 `existing_titles` 必须按**最新倒序**取（勿按 id 升序只给最早 50 条），防止冷门栏目反复撞近期标题而停产。

### 积木 4：严格 JSON 契约、解析容错与 Reviser 闭环

1. **JSON 契约**：开启 `response_format: json_object`（替代脆弱的 `===TITLE===` 分隔符），并在提示词里写清**数组元素的键名结构**（如 `facts: [{"id", "claim", "attribution", "basis", "source_refs", "numbers"}]`），防止模型自造 `statement`/`fact`/`text` 别名。
2. **解析层 5 项必做容错**：
   - 剥离首尾 ` ```json ... ``` ` 代码块，失败时用 `/\{.*\}/s` 截取最外层 JSON 重解析；
   - `tags` 兼容模型偶发返回对象（`{"key": "sec/tag"}`），取首个字符串值，防止 `Array to string conversion`；
   - 正文 Markdown 链接 `[text](url)` 先转为 `<a href="url">text</a>`，再按 `context` 白名单剥离站外/幻觉链接（只留锚文本）；
   - `429` 限流冷却保护（如 15 分钟暂停派发）+ 写稿前/后拒答文本检测（先将弯撇号 `’` 统一为 `'` 再匹配）；
   - 记录 `input / cached / output` token 用量用于核算缓存命中率。
3. **Reviser 双配额与词数双向护栏（5 铁律）**：
   - 同样隔离原文；仅输入 `draft`、`issues`、事实/数据/内链与 `current_words`；
   - **拆分为独立双配额**：`$gateRevised`（常规规则门禁 `≤1` 次；仅当正文词数已达标 `>= floor`、未命中原创度重叠与未核实数字硬伤、且仅剩轻量正则/措辞问题如 `MISSING_INFO_META / STOCK_PHRASES / PROMPT_LEAK / BOILERPLATE_OPENING / VAGUE_ATTRIBUTION` 时，允许至多 **2 次** 定向块清理，不放宽任何门禁）与 `$verifyRevised`（终审 `VERIFY` 非 `critical` 风险严格 `≤1` 次），避免初稿触发一次静态小修就把终审修订机会耗尽，也避免模型单次改写否定句再踩措辞正则导致整稿报废；`VERIFY` 返回的 `draft_excerpt` 匹配正文前须做弯直引号/连字符/空白归一化；
   - 门禁每条可修 issue 须附**英文精确 `fix` 指令、具体命中的违规短语与目标数值**（如具体字符区间、触发拦截的套话/泄露词/缺料元评论/模板 H2 原文、需补充的 `[[DATA:n]]`），绝不只丢一句笼统的“Remove boilerplate”；
   - 重合句必须**重写句式与因果顺序**，禁止原地换同义词；
   - **双向词数护栏（防反向扩写 + 防删改跌穿）**：(1) 当 `issues` 含 `repetition / low_value` 且当前词数已 `>= floor` 时，将传给修订器的 `target_words` 封顶为 `max(floor, min(target, current_words))`，要求优先删减合并复读句而非反向扩写；(2) 透传 `current_words` 给修订器，在接近 `min_words` 时用等长事实改写替代被删句，校验接受阈值用 `new_words >= max(min_words, floor(old_words * 0.90))`（禁止硬写 `>= old_words`）。

---

## 三、配套门禁体系、独立增量终审与防误报坑位

**门禁三层防线**：
1. **确定性规则门禁**：致命硬伤（叙事字数低于当前档位可修底线、缺 `<h2>`、缺合规来源、幻觉 `[[DATA:n]]` 编号）直接 `reject`；可修问题（重合率超标、单篇同 8-gram 重复 ≥3 次、未核实数字、标题/导语超长或撞车、空洞开场白、模糊无来源归因、缺料元评论、模板 H2/骨架照抄、套话/自我引用超标、漏引数据块、形态缺失结构元素、泄露词）判 `needs_revision` 交 Reviser 修订后全量重检。
2. **独立终审门禁（`VERIFY`）**：规则门禁通过后，由独立审稿模型对照 `supporting_passages` 与 `specifications` 同步输出 3 项 0–5 评分与风险等级，执行 **SOP 硬门槛（覆盖总分）**：
   - `accuracy < 4`：不得发布（**校准口径**：保守的读者防误读/核查提示只要不编造数字或政策，不按事实错误扣低 `accuracy`）；
   - `attribution < 3`：不得发布；
   - `information_gain < 3`：判 `low_value`，若修订后仍 `< 3` 直接拒稿不做独立页（**校准口径**：明确作者受 `INTEGRITY` 约束不得编造外部数字，不能因未引入源外数字就一律给 2 分；`1–2` 分专打跨段复读、泛泛背景或薄源换词，`3` 分给紧凑无注水、将给定事实/官方规则重组为清晰决策框架与核查边界的稿件，`>=3` 须填 1–3 条 `added_value`）；
   - `risk_level` 为 `high` 或 `critical`（重大事实/安全/法律/未决指控风险）：`critical` 直接拒稿不自动修订，`high` 未解决不得自动发布。
3. **上线校验流程**：新站或新垂类首轮先开 `gate_mode = observe`（阈值类只记录不拦截），跑通 20–50 篇真实素材校准阈值后再切 `enforce`。

**6 个高频误报与漏网避坑**（具体正则与阈值见 `references/gates-and-wordlists.md`）：
1. **专名与法定定义归一 & 多源一次遍历汇总**：机构与标准全称（如 `National Highway Traffic Safety Administration`、`Environmental Protection Agency`、`Department of Energy`、`Insurance Institute for Highway Safety`、`Federal Motor Vehicle Safety Standards` 等）会推高 5-gram、8-gram 与最长公共片段 → 在分词前做**官方机构/标准全称归一为简称**（或配领域 `exempt_phrases` 替换成单 token），最长公共串阈值用 **12 词**（禁 13 词连续重合）；且 `originality()` 遍历多源时须**一次遍历汇总全部超标来源与联合重合片段后统一回报**（勿遇首个超标源即 `return`，防修订完第一源后又撞第二源耗尽配额）。
2. **引语豁免**：计算正文与原文重合前，剔除允许的原样引语，剥标签、解码 HTML 实体、统一弯直引号，并**容忍引语末尾标点差异**（`"discipline,"` vs `"discipline."`）。
3. **指令泄露误报与上游自伤**：`PROMPT_LEAK` 严禁匹配裸 `the input`（加密/技术文常规词）、裸 `supplied`（`"agencies supplied information"`）或裸 `material / listed`（制造/汽车高频词），必须带特定定语或介词短语结构，同时纳入 `\b(?:supplied|provided)\s+here\b` 拦截 `"supplied here" / "provided here"`；并禁止 Planner / Writer 在拼装 `reader_question` 时自带 `"supplied data"` / `"provided references"`。
4. **单篇自重复剔除 `<table>` & 块级补换行**：单篇内同一 8-gram 重复 ≥3 次拦截及 8-gram 唯一率（<80%）**只检查叙事正文（剔除 `<table>...</table>`）**，避免汇总表复现正文短语被误杀（对 `sources` 与站内旧文的原创检查仍覆盖完整含表正文）；剥标签前对 `</h[1-6]> / </p> / </li> / </td> / </th> / </tr>` 补 `\n`，防 H2 或表格单元格粘连。
5. **数字核对 `NumberCheck`（含 `+/-plus` 与区间两端）**：豁免 `<aside class="example">`、专有编号术语（`401(k)`、`S&P 500`、车型/法案代号）；提取前先剔除完整日期；禁吞年份所有格尾引号（如 `2027’s` → `2027’`）；允许四舍五入（~1%）与常见单位换算；**必须支持 `60+` / `60-plus`（避开 `plus a` 误匹配为安培 `a`）及范围表达两端数字（如 `15 to 60+ miles`、`25–40 kWh`、`$35,000–45,000`）**，防止忠实引用官方区间被误杀。
6. **去重词数报错**：统一由 `PublishGate` 输出单条词数不足报错，勿在编排器中重复追加第二条同义报错。

---

## 四、批量写稿质量巡检与发布后复盘 SOP

每新上线站点或每批量生成 **100–200 篇**后，执行一次 6 维度巡检：
1. **高频 4-gram 扫描**：统计正文前 30 个高频 4-gram，抓出模型新冒头的隐蔽口癖、空洞开场白与模板内链句。
2. **标题与 H2 分布**：检查冒号式 `"X: Y"` 占比（目标 ≤ 20%）、`"How to…"` 占比、首词及 H2 开头是否集中。
3. **篇幅与组件去模具分布**：检查字数是否自然拉开（如 550–1400 词，避免 90% 扎堆窄带）、`short_answer` / `faq` / `<table>` / `<aside>` 是否随意图自然出现（严禁全站 100% 标配同一组部件或 `faq` 僵化卡在 4 条）。
4. **拒稿与跳过归因**：检查 Top 3 失败原因——若某规则短期集中误杀正常文章，优先排查门禁误报或抽取范围过窄，**严禁靠直接放宽整体原创或增量阈值来凑通过率**。
5. **同源复读与配图审计**：
   - **同源衍生审计**：按 `section + 排序后的 reference_urls` 分组统计已发布专题，确认每组 **≤ 2–3 篇**（严防单源衍生数十篇灌水）；同步抽检共用参考页文章是否复读无关背景、站内 8-gram 自重复率；
   - **自动配图 4 项防雷**：(1) 中心 70% 区域亮度检测拦截纯黑夜空/剪影帧（防竖图裁切变纯黑方块）；(2) 并发拉图对 `source_url` 加原子下载锁、本地 LRU 回退加短时原子占位锁防同秒撞图；(3) 反合成/AI 假图过滤必须同时匹配 `tags + URL + 作者名`；(4) 图说使用主标签或中性场景描述，勿直接照抄文章标题。
6. **发布后 7 / 28 / 90 天 GSC 复盘**：按主题、来源类型与文章形态分组核查索引率、展示、点击与真实查询词——未索引先排技术与重复；有展示低 CTR 改标题；有点击低停留查导语与增量；大面积无表现则回退收紧选题准入门槛与信源池。

**闭环治理原则**：发现新口癖或低索引来源后，同步更新「Prompt 禁用 + 门禁词表 + 信源权重」；存量老稿按命中阈值筛选后批量重跑，且必须记录可回滚标记（新稿被门禁拒时自动恢复旧文上线状态，防止删减存量有效页面）。

---

## 五、存量项目改造核对清单

改造 `evnews`、`financewire`、`homeguide`、`newsflow` 等已有改写站点时，按收益从高到低依次核对：
- [ ] **选题准入、前置词数、官方补强边界与综合源解锁**：`min_source_words` 调至 `350`；综合源 `lock_category = false`；`FactExtractor` 区分 `section: null` 与低分/skip，客观单源按 65–79 先抽后补，单源二手无官方/数据/多源增量不发独立页；新闻官方补强 `enrichment` 须跳过 selection screen、明确告知官方页不点名具体品牌/车型并按技术类别抽 `2–6` 条（上限 `max_facts = 8`）、要求独立改写且独立记 `stage = enrichment`。
- [ ] **分层动态篇幅 + 意图驱动去模具**：按事实密度与是否有结构化规格分档（`news` 按主新闻事实数 `primaryFactCount` 定档为 `<14: 400/520 (revisable 300)` 与 `>=14: 500/650 (revisable 350)` 并配专属 2–3 节新闻倒金字塔大纲，严禁错套科普指南骨架；科普/指南维持 `550–900` 词，无规格 `<=22` 事实硬裁剪 ≤3 节、不拉千字；`$specCount < 2` 不强套 `spec_comparison` 表格；透传 `search_intent`；清理 Planner 里的 `1000-word` 与 `supplied data`）；废弃跨站雷同 7 版式与全站必出三件套。
- [ ] **System/User 缓存拆分**：动态变量全部移入 `user` JSON，保持 `system` 静态且 ≥ 1024 tokens；多站建议在网关配置差异化模型路由。
- [ ] **封杀缺料元评论、套话变体、空洞开场、泄露词与原创防误报**：上线 `MISSING_INFO_META`（阈值=1）、复数/夹词版 `STOCK_PHRASES`、含 `supplied/provided here` 的 `PROMPT_LEAK`、`originality()` 多源一次遍历汇总 + 官方机构/标准全称归一、单篇 8-gram ≥3 次（剔除 `<table>` + 块标签补 `\n`）及区间/`+/-plus` 数字核对。
- [ ] **单源衍生硬上限**：双轨专题 Planner 强制单条参考 URL 同栏目 ≤ 2–3 篇、全站 ≤ 4 篇，传**最新倒序** `existing_titles`。
- [ ] **双修订配额 + 校准版独立终审**：拆分为 `$gateRevised`（常规 ≤1，词数达标且无数字/原创硬伤的纯轻量措辞问题允许 ≤2 次定向块清理）与 `$verifyRevised`（严格 ≤1），终审校验 `accuracy ≥ 4`、`attribution ≥ 3`、`information_gain ≥ 3`（不与 `INTEGRITY` 冲突，保守提示不扣 `accuracy`）；修重复时封顶 `target_words` 并透传 `current_words`。

---

## 六、高价值 / YMYL 单篇精编工作包（人机协作模式）

日常批量资讯走上述自动化流水线；对于**高风险 YMYL（金融产品、投资建议、重大监管/安全/医疗/未决指控）或核心 Pillar 长文**，不建议无人值守自动直发，可按 SOP 分阶段产出可审查中间稿并由人工打开核对一手链接后发布：
1. `01_topic_assessment`（选题 100 分评分与增量机会）→ 2. `02_source_register`（A/B/C/D 来源分级与可打开 URL）→ 3. `03_fact_sheet`（五类事实表 + 冲突/未知清单）→ 4. `04_seo_brief`（搜索意图、SERP 前 5–10 差距与大纲）→ 5. `05_draft` → 6. `06_fact_check`（逐句风险表：Critical/High/Medium/Low）→ 7. `07_publish_scorecard`（100 分终审决策卡与人工签发）。
