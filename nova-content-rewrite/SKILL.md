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
- **`EXTRACT` 区分“超栏目”与“低分/淘汰”，并隔离一手事件补强与通用官媒百科**：
  - 仅当主题不属于任何允许栏目或无实质内容时才置 `section: null`；属于栏目但分低时保留匹配 `section` 与真实 `selection_score / decision`（防止日志全部吞成 `out_of_scope` 失明）。含具体事件/技术/政策数据的客观单源新闻按 `65–79` 正常抽事实卡，交后端补证后再终判“单源无增量是否跳过”，不要让 `EXTRACT` 在看不到后端数据前盲目提前 `skip`。
  - **严禁把通用官方百科当成无条件补强回退**：外部补强必须严格区分**一手事件源/独立第二报道（`event_source = true`）**与**通用官媒/法规百科参考页（`event_source = false` / `background_reference = true`）**。
    - 一手事件文档或独立第二报道：抽 `2–8` 条（日志 `stage = enrichment`），在大纲筛选与信息增量校验（`gain_proof`）中强制保留并引用；
    - 通用官媒/法规百科参考页（如标准说明、通用常识页）：**仅当新闻事实确涉法规/测试标准/接口口径边界时才按需引入，且抽取上限收紧为 `≤ 3` 条**（提示词跳过 selection screen，告知官方页不会点名突发事件中的品牌/型号，按技术类别独立改写决定性规则），绝不让通用常识撑出一个完整“官媒科普尾巴 H2”。**大纲筛选与 `gain_proof` 校验只强绑一手事件源与独立第二报道，解除对通用百科的强绑定**；**仅限 A 级一手官方公告/高密度原始硬新闻**（如 `selection_score >= 75` 且主源独立事实充沛）可凭多条主源事实交叉综合直接放行交终审把关（**C 级单一二手媒体转述若无外部一手/数据/多源增量仍须严格遵循 SOP 1.1 淘汰不做独立页**），根治“上游强贴通用百科 → 下游终审当 `generic_filler` 枪毙”的高拒稿死循环。
- **选题均衡与跨天防撞题**：
  - **主域名 + 单品牌日上限**：除单源日上限外，调度层增设**主域名日上限（建议 ≤ 3）**与**单品牌/核心实体日上限（建议 ≤ 3）**，对同日已覆盖品牌移除热门实体加权，防头部品牌与高频单一源吞占全站产能；
  - **非锁定源软栏目限流**：对 `lock_category = false` 的综合源在派发前做轻量规则软归类计数，超单栏日配额时降权后置（配额未满再回补）；
  - **7 天跨天防撞题预筛**：抓取全文前增加 **7 天同品牌 + 专有词/版本词** 冷却检查（剔除地区/泛词，明显不同事件大类如召回 vs 功能更新直接放行，防同车型不同新闻被误杀），并复用站内覆盖/语义索引对“标题+摘要”做低成本预筛，拦截同事件连续多天重复成稿；
  - **数据/科普选题按 `type` 轮询**：候选池禁用 `orderBy('id')` 单查询 `limit` 顺序消费（易被积压的 `evergreen` 占满窗口），改为按 distinct `type`（如 `comparison / ranking / model_year / glossary / evergreen`）分别取最早 N 条合并后交替轮询。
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
- **文章成品态与采编任务态双枚举分离（硬契约）**：新内容站宿主 `Article` 模型引入 `Inova\NovaRewrite\Concerns\HasArticleStatus`（自动 cast 为 3 态 `ArticleStatus`：`draft` / `published` / `archived`，统一 `scopePublished` / `isLive`，迁移默认 `draft`、时间列统一 `published_at`），上游采集/改写任务表（`rewrite_tasks` / `events` / `explainer_ideas` 等）统一 cast 为 6 态 `Inova\NovaRewrite\Enums\WorkStatus`（`pending` / `queued` / `done` / `rejected` / `failed` / `skipped`，重复/过期/超限等主动放弃原因统一落 `skipped` 并写入 `note` 或 `skip_reason`）。未过门禁拒稿与写稿过程态只留任务表，严禁写入 `articles.status`；301/410 URL 治理统一交 `inova/nova-admin` 的 `url_rules` 表（旧文章置 `archived`、不动 `published_at`），严禁自造 `gone` / `merged` / `withdrawn` / `held` / `discarded`；业务代码、查询（含原生 SQL 参数绑定）与测试严禁硬编码状态字符串，统一引用 `ArticleStatus::*` / `WorkStatus::*` 枚举；验收与迁库核查运行 `php artisan content:doctor --strict --check-db`。
- **防 Replicated Content 红线**：优先一手信源并结合代码计算的数据对比块；新 RSS 改写站只发布近 7 天事件，**严禁倒填历史发布日期**。
- **双轨配额统一锁控（防常青轨绕过日限）**：凡“突发新闻 + 常青深度专题”双轨站，常青专题落库必须与突发新闻共享同一 `publication_days.used`（`daily_limit`）与 `section_daily_cap` 计数，并在**派发层 + 调 AI 前预检（省 Token）+ 发布事务 `lockForUpdate()` 原子扣减**三层拦截；发布总暂停开关（`newsroom_settings.paused`）须同时锁住双轨；配置须满足 `section_daily_cap × 主栏目数 >= daily_limit`，防止无常青轨栏目被单栏 1 篇卡死。
- **存量迁站“库存封存 + 随机时刻滴灌”（反新域首日爆发）**：本地预生成大批量稿件上线时，用 `status = 'draft'` 做库存池，**严禁写未来 `published_at` 充当定时发布**（否则 `published_at >= today()` 会把未来排期全算成今日已发堵死配额与仪表盘，且到期显现不触发 `Sitemap::invalidate()` 刷边缘缓存）。首日按主栏轮询均衡保留公开篇数（突发优先；需即时解锁索引时留足每栏 ≥2 篇）并把当日 `used` 锁至保留数防首日超发；定时滴灌按剩余工作窗口与剩余配额动态计算随机分钟间隔写入缓存（防整点/固定间隔机器节律），每次放稿后即刻 `Sitemap::invalidate()` 并重建预热 XML Sitemap；滴灌仅受发布总开关控制、**与 AI 自动写稿暂停开关解耦**，一键切换纯库存（零 AI 费）与突发混跑。
- **采集器与图库 `User-Agent` 禁硬编码历史域名**：统一封装静态方法动态读取 `config('app.url')`，无合法 URL 时退回中性标识，严禁把旧站域名留作兜底默认值。
- **统一 AI 改写网关与分阶段采样**：站点 AI 改写统一走自建 Magpie 网关 `https://magpie.h5devops.top`（路由组 `rewrite-default`，部署在 `webdeploy:/www/docker/magpie`，本地源码 `~/novacode/magpie-deploy`），旧网关 `aigw` 已停用。多站并行运营时，建议按站点在网关配置差异化模型路由，避免跨站共用同一默认嗓音；**单站内部必须分阶段配置采样参数**（禁止全链路锁死同一低温导致句法高度收敛）：
  - 抽取 / 终审 / 规划 / 竞争评估：**`temperature ≈ 0.2`**（保 JSON 契约稳定与核查严谨）；
  - 正文生成：**`temperature ≈ 0.55`** + 轻度 **`frequency_penalty ≈ 0.15`**（环境变量可配，提升句式与选词自然度）；
  - 修订 / 元数据候选：**`temperature ≈ 0.35`**（既能改出新句式又稳守事实边界）。
  换网关迁移文件须写死目标值（更新脚本先 `migrate` 后 `optimize:clear`），`.env.example` 不要显式覆盖网关变量。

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
- **分频道静态编辑人设**：多频道站点在 `system` 中静态定义各一级频道的差异化编辑视角与语气（保持 `system` 逐字节静态以保 Prompt Cache），通过 `user.section` 激活对应人设，避免技术、实操与行业快讯全站同腔。

### 积木 2：事实诚信与防泄露（跨站通用铁律）

1. **零编造与绝对化/政策状态硬线（SOP 4.3 & 9.1）**：禁止编造数字、日期、引语、人名、机构、因果或事件；严禁无证据的绝对化判断（`first / largest / only / historic`）与夸大政策状态（严禁把“提议/评审/咨询中”写成“已批准/已实施”，尤其标题与正文必须一致）；无依据的泛化 `"100%"` 一律禁用（改用 `in full / completely`）。科普虚构算例必须包在 `<aside class="example">…</aside>` 中与正文数字核对隔离。
2. **禁止第一人称实测/亲历**：禁用 `we / our team / our editors / I` + `tested / drove / analyzed / interviewed / measured`。
3. **去助手味 / 防指令泄露 / 未知信息边界（SOP 4.2 自动化纠偏）**：绝不出现 `fact sheet`、`provided/supplied data`、`supplied here`、`provided here`、`the input`、`summary box`、`the analysis below` 等字眼。SOP 要求不推测补齐未知信息，但在自动化生产中**严禁把细节缺失写成高频元评论或否定留白式 H2**（如 `"the report does not specify…"`、`"...without test results"`）：仅当核心限制/未定状态（如尚未获批或未公布生效期）缺失会误导读者时，以正面陈述已确认边界或精炼说明一次，其余次要缺口一律静默省略。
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
   - **支持自然导语（`lead_html`）、禁用等权切块与打破纯文字墙**：
     - 严禁全站 100% 无导语直接 `<h2>` 起手。Writer 输出增加可选 `lead_html`（1–2 段 `<p>`，置于首个 `<h2>` 之前），对 `inverted_brief` / `impact_analysis` 明确要求先用自然导语交代核心事件或影响，再接 1–3 个非对称 `<h2>`；
     - **严禁向模型传入 `section_word_target` 机械均分每节字数**（实测会把各节压成 CV ≈ 0.16 的等长方块），改为按事实密度自然拉开节长（允许短节仅 1 段或简明列表）；
     - 结合形态与事实密度向 `user` JSON 注入轻量 `layout_rhythm`（如 `compact_prose / lead_plus_bullets / subhead_breakdown / key_figures_table`，仅作节奏建议不硬凑），当存在 ≥ 3 项并行条件/步骤/参数时自然使用 `<ul>`/`<ol>`、`<h3>` 或简表，破除纯 `<h2>+<p>` 文字墙；
     - 科普 `EXTRACT` 虽跳过 selection screen，仍须明确输出准确 `search_intent`（勿默写示例值），且 `spec_comparison` 仅限 `comparison` 意图且 `$specCount >= 2` 时启用（切勿把顺带提及多个实体的 `explainer` 强转为对比表）。
   - **骨架 H2 严禁原样照抄、快讯专属大纲与节数硬裁剪**：提示词中写明 `structure` 仅供叙事角度参考，门禁校验正文 `<h2>` 不得与骨架模板标题大小写归一化后完全一致；**`inverted_brief` 快讯必须使用专属 2–3 节新闻原生倒金字塔角度大纲（建议 5 套互不雷同轮换），严禁错套科普指南的对比/定义骨架**；科普/指南在无结构化规格（`$specCount === 0`）且 `<= 22` 条事实时，骨架硬裁剪至最多 3 节，仅 `>= 23` 条事实或 `$specCount >= 2` 才允许 4 节，彻底消灭第 4 节沦为“复读总结节”；正文与所有形态遵守**“一次原则”**（术语定义全篇只讲一次，通用核查建议最多一次，禁跨段复述同一车速/费率/版本清单）。
2. **动态篇幅（打破固定 1000+ 词硬凑注水）**：
   - **增量优先于篇幅**：严禁把只有 8–22 条纯文本事实（`$specCount === 0`）的素材强逼模型拉长到 900–1300 词（6 轮生产实测证明：无规格硬拉千字必然诱发 4–7 次跨段车轱辘复读与律师腔注水）。
   - **分层篇幅基线**（`user` 中 `min_words` 设门禁底线 **+ 50** 余量；同步清理 Planner 提示词里残留的 `"1000-word article"` 为 `"focused 600–900-word article"`；防薄页全局硬底线 `MIN_WORDS` 可设为 `400`，科普/指南在 `wordBudget()` 独立守住 `550–900` 词）：
     - `news`（`inverted_brief`）：**按主新闻事实数（`primaryFactCount`）而非被官方补强膨胀后的总事实数定档**——`<14` 事实 `min 400 / target 520 / revisable 300`，`>=14` 事实 `min 500 / target 650 / revisable 350`（确保紧凑新闻简讯不靠注水凑字数且合理初稿有修订机会，绝不对新闻要求 900 词）；
     - 无结构化规格（`$specCount === 0`）的 `impact / how_to / explainer / comparison`：严防“20+ 碎事实踩高档强拉 950 词逼出战术/商业外推与复读”，建议平滑收紧为 `<12` 事实 `500/600`、`12–24` 事实 `580/720`、`>=25` 事实 `680/850`（或 `<15` 事实 `550/700`、`15–22` 事实 `650/800`、`>=23` 事实 `700/900`）；并在 Writer/Reviser 显式禁止补充事实卡外的通用点评、战术/商业/心理推演，点名封杀高频复发套话（如 `"That distinction matters"`）；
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
   - **警惕并破除“新式合规免责八股”**：早期低级套话清除后，过严的防幻觉与归因指令极易把文章反向塑造成更隐蔽的新八股——必须通过克制的归因节奏与轻量块级门禁拦截（阈值宁保守防误杀与修订死循环）：
     1. **高频转述动词堆砌**：同源单节首句交代归因后，后续已确认事实用自然叙述句承接，严禁句句堆砌 `reports / says / notes`；门禁仅在明显超标时触发轻量措辞修订（建议基线：叙事正文每百词 `> 3.5` 次且总数 `≥ 14` 次，或同段连续 3 句归因起手；正则须避开 `state/states/report/note` 防 `solid-state / United States / state of charge` 误杀）；
     2. **元报道指代腔**：封杀 `the outlet reports / the publication notes` 等把来源当抽象文本评述的写法（阈值 = `1`，匹配 `the outlet` 须限定报道动词防误杀电气/插座文中的 `wall outlet`），直接写机构/媒体/发布方名称；
     3. **`X, not Y` 否定留白式 H2 扎堆**：禁止用 `...not operating permission`、`...without test results` 等否定留白做小标题，门禁拦截单篇 `≥ 2` 个否定留白式 H2（`not / no / without / unconfirmed`）；
     4. **机械 `For buyers/owners/shoppers/drivers/fleets...` 决策框收尾**：禁止千篇一律以面向读者的免责/核查框收束；该类依赖近期已发数据库的跨篇软门禁**仅挂在写稿/修订闭环**（近 5 篇已发 ≥ 2 篇同款末段时触发轻量修订），严禁挂在终局落库硬门禁或批量 `regate`，防多 Worker 并发落库与历史重检误杀。
   - **自我引用式内链句**：`"{Site} has explained…"`、`"{Site}'s guide to…"`、`"as described in this guide to…"`、`"readers can also consider…"`（要求内链直接嵌在陈述事实的句子中，且仅链同主题）。
5. **跨篇多样性闭环、标题与单源衍生防漂移**：
   - **持久化结构元数据 + 跨篇反模式注入**：文章表落库 `search_intent`、`article_format` 与 `structure_signature`（如 `lead:1|h2:2|ul:1|table:0|faq:0`），支撑服务端轮换与巡检；写稿时向 `user` JSON 注入同栏近期 `recent_h2_samples`、全站近期 `avoid_title_patterns`（当近 15 篇中冒号式、`"How "` 开头或同一高频标题动词如 `Adds/Targets/Reports/Offers` 占比超线时动态规避）及轮换选出的 `layout_rhythm`（保持 `system` 静态保缓存）。
   - **标题多样性与轻量 3 选 1 修复**：明确要求优先**直陈句标题**，限制 `"Topic: What/How…"` 冒号式、`"How to…"` 与单一动词句式；禁止在 prompt 示例里反向示范套路标题。当正文已过审仅标题撞车/超界或支撑校验不通过时，走 **3 选 1 轻量元数据修复**（且写前软标题句式改写与终审标题核验修复的配额须相互独立），不丢弃或重写整篇正文。
   - **H2 禁模板前缀**：禁止 `"The short answer:"`、`"Quick overview:"`、`"What it is:"`、`"Key takeaways:"`。
   - **动态条数**：`key_points` / `faq` 必须随文体和内容决定（新闻/影响分析允许 `faq = []`），勿默认凑 4 条、勿复述 `dek`。
   - **共享参考页防串题**：多个科普选题共用同一官方参考页时，**科普写稿阶段优先仅抓取当前选题明确指定的参考 URL**（勿整栏打包抓取），且在**事实抽取阶段**传入当前文章 `topic` 并采用**平衡口径**（先抽与 `topic` 直接相关事实 → 再补读者必需背景规则 → 只跳过明显属其他主题段落 → 尽量 ≥10 条），兼顾贴题与抽取成功率。
   - **单源衍生硬上限（防“一鱼五十吃”踩 AdSense 红线）**：双轨专题规划器（Planner）必须统计每条 `reference_url` 在 `pending / queued / published` 中的累计使用次数并同时设**同栏目硬上限（≤ 2–3 篇）与跨栏目全站硬上限（≤ 4 篇）**，达上限的旧源直接剔除候选池、宁缺毋滥；避免快速冲量期把 1 篇源文反复衍生数十篇同质长文触犯 Google Scaled Content Abuse。同时传给 Planner 的 `existing_titles` 必须按**最新倒序**取（勿按 id 升序只给最早 50 条），防止冷门栏目反复撞近期标题而停产。

### 积木 4：严格 JSON 契约、解析容错与 Reviser 闭环

1. **JSON 契约**：开启 `response_format: json_object`（替代脆弱的 `===TITLE===` 分隔符），并在提示词里写清**数组元素的键名结构**（如 `facts: [{"id", "claim", "attribution", "basis", "source_refs", "numbers"}]`），防止模型自造 `statement`/`fact`/`text` 别名。
2. **解析与组装层 6 项必做容错**：
   - 剥离首尾 ` ```json ... ``` ` 代码块，失败时用 `/\{.*\}/s` 截取最外层 JSON 重解析；
   - **裸文本 `<p>` 自动包裹防护**：组装 `lead_html` 与各节 `body_html` 时，检测未被块级标签（`<p>/<h[2-6]>/<ul>/<ol>/<table>/<blockquote>/<aside>` 等）包裹的裸文本块，按空行（`\R{2,}`）自动包裹 `<p>…</p>` 再交 HTML 清洗器统一过滤，防止模型偶发只输出 `<h2>` + 纯文本（0 个 `<p>`）导致段落切分、标题核验与广告插位整体失效；
   - `tags` 兼容模型偶发返回对象（`{"key": "sec/tag"}`），取首个字符串值，防止 `Array to string conversion`；
   - 正文 Markdown 链接 `[text](url)` 先转为 `<a href="url">text</a>`，再按 `context` 白名单剥离站外/幻觉链接（只留锚文本）；
   - `429` 限流冷却保护（如 15 分钟暂停派发）+ 写稿前/后拒答文本检测（先将弯撇号 `’` 统一为 `'` 再匹配）；
   - 记录 `input / cached / output` token 用量用于核算缓存命中率。
3. **Reviser 双配额、纯元数据轻量修复与词数双向护栏（5 铁律）**：
   - 同样隔离原文；仅输入 `draft`、`issues`、事实/数据/内链与 `current_words`；
   - **拆分为独立双配额 + 纯元数据不阻断整篇 + 终审分流与 `max_tokens`**：
     - 终审 `VERIFY` 调用 **`max_tokens` 须设为 `>= 4500`**（防长篇科普 JSON 截断报非合法 JSON）；
     - `$gateRevised`（常规规则门禁 `≤1` 次；仅当正文词数已达标 `>= floor`、未命中原创度重叠与未核实数字硬伤、且仅剩轻量正则/措辞问题如 `MISSING_INFO_META / STOCK_PHRASES / PROMPT_LEAK / BOILERPLATE_OPENING / VAGUE_ATTRIBUTION`、元报道腔、归因密度过高、否定式 H2 扎堆或重复收尾时，允许至多 **2 次** 定向块清理，不放宽任何门禁）；
     - 终审仅 `headline` 修复（含 `supported=false` 且 `headline_supported=true` 但 `fixes` 全为 `headline`）直走 3 选 1 `metadataFixer` 不耗正文修订配额；终审正文修订后的本地复检须拆分 `bodyGate` 与 `metadataGate`，正文过检仅剩纯元数据问题自动走 `metadataFixer` 挽救；
     - 终审二次定向补修：保持低分（`accuracy < 4 / attribution < 3 / information_gain < 3`）、`high/critical` 风险及 `unsupported` 硬伤严格限 **`1` 次**；仅当评分全达标、非高风险且仅剩 `<= 2` 条非幻觉单句微调（`scope / phrasing / clarity / repetition / attribution / headline`）时允许第 **2 次** 终审定向修订；
     - 当正文无事实/原创/高风险硬伤，**仅剩标题支撑、标题句式撞车或摘要超界等纯元数据问题时，放行至独立 `metadata` 3 选 1 轻量修复**，不因元数据问题阻断终审或丢弃已通过正文；`VERIFY` 返回的 `draft_excerpt` 匹配正文前须做弯直引号/连字符/空白归一化；
   - 门禁每条可修 issue 须附**英文精确 `fix` 指令、具体命中的违规短语与目标数值**（如具体字符区间、触发拦截的套话/泄露词/缺料元评论/模板 H2 原文、需补充的 `[[DATA:n]]`），绝不只丢一句笼统的“Remove boilerplate”；
   - 重合句必须**重写句式与因果顺序**，禁止原地换同义词；
   - **双向词数护栏（防反向扩写 + 防删改跌穿）**：(1) 当 `issues` 含 `repetition / low_value` 且当前词数已 `>= floor` 时，将传给修订器的 `target_words` 封顶为 `max(floor, min(target, current_words))`，要求优先删减合并复读句而非反向扩写；(2) 当终审删去 `unsupported / scope / repetition` 句且原稿已达底线时，接受阈值允许收紧至 **`$floor`**（而非死卡 `old_words * 0.90`，防止删掉幻觉句后反被字数护栏误拒收）；其余修订透传 `current_words`，校验接受阈值用 `new_words >= max(min_words, floor(old_words * 0.90))`（禁止硬写 `>= old_words`）。

---

## 三、配套门禁体系、独立增量终审与防误报坑位

**门禁三层防线**：
1. **确定性规则门禁**：致命硬伤（叙事字数低于当前档位可修底线、缺 `<h2>`、缺合规来源、幻觉 `[[DATA:n]]` 编号）直接 `reject`；可修问题（重合率超标、单篇同 8-gram 重复 ≥3 次、未核实数字、标题/导语超长或撞车、空洞开场白、模糊无来源归因、缺料元评论、模板 H2/骨架照抄、套话/自我引用超标、漏引数据块、形态缺失结构元素、泄露词）判 `needs_revision` 交 Reviser 修订后全量重检。
2. **独立终审门禁（`VERIFY`）**：规则门禁通过后，由独立审稿模型对照 `supporting_passages` 与 `specifications` 同步输出 3 项 0–5 评分与风险等级，执行 **SOP 硬门槛（覆盖总分）**：
   - `accuracy < 4`：不得发布（**校准口径**：保守的读者防误读/核查提示只要不编造数字或政策，不按事实错误扣低 `accuracy`）；
   - `attribution < 3`：不得发布；
   - `information_gain < 3`：判 `low_value`，若修订后仍 `< 3` 直接拒稿不做独立页（**校准口径**：明确作者受 `INTEGRITY` 约束不得编造外部数字，不能因未引入源外数字就一律给 2 分；`1–2` 分专打跨段复读、泛泛背景/硬贴通用官媒百科或薄源换词，`3` 分给紧凑无注水的有效组织——对 `news` 凭具体事件边界、数字对比或时间线即可达标，**不强求每篇新闻结尾都硬凑“购车/用车核查框架”**，对指南/分析则看清晰决策框架与核查边界，`>=3` 须填 1–3 条 `added_value`）；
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
2. **标题、H2 与新式八股分布**：检查冒号式 `"X: Y"` 占比（目标 ≤ 20%）、`"How to…"` 占比、单一动词句式集中度，以及否定留白式 H2（`X, not Y`）、元报道腔（`the outlet/publication`）、末段 `For buyers/owners...` 收尾占比。
3. **篇幅、节奏与结构签名去模具分布**：按落库的 `search_intent` / `article_format` / `structure_signature` 检查形态分布、字数是否自然拉开（如 500–1400 词，避免 90% 扎堆窄带）、无导语 `<h2>` 起手占比、纯 `<h2>+<p>` 文字墙占比、各 H2 节长均分度（警惕 CV 过低的等权方块）以及 `short_answer` / `faq` / `<table>` / `<aside>` 是否随意图自然出现（严禁全站 100% 标配同一组部件或 `faq` 僵化卡在 4 条）。
4. **拒稿与跳过归因**：检查 Top 3 失败原因——若某规则短期集中误杀正常文章，优先排查门禁误报或抽取范围过窄，**严禁靠直接放宽整体原创或增量阈值来凑通过率**。
5. **同源复读与配图审计**：
   - **同源衍生审计**：按 `section + 排序后的 reference_urls` 分组统计已发布专题，确认每组 **≤ 2–3 篇**（严防单源衍生数十篇灌水）；同步抽检共用参考页文章是否复读无关背景、站内 8-gram 自重复率；
   - **自动配图与免版权图库 6 条铁律（统一复用 `Inova\NovaRewrite\Collect\StockImageMatcher`，`inova/nova-rewrite >= 1.5.0`）**：
     1. **按文章主题现搜优先，本地池仅做 429 兜底**：写稿完成时以最终标题经 `StockImageMatcher::buildTopicQueries()` 剥离弯直撇号人名/品牌所有格与泛词、展开视觉同义词后实时搜 Pixabay（降级免 Key Wikimedia Commons），同步转存本地 3 档 WebP 入库沉淀；**严禁靠 6 张/栏的小容量预拉池硬撑细分文章**；
     2. **主标签 + 垂类上下文排序 + 跨垂类自动守卫**：候选图必须同时通过 `StockImageMatcher::isExcludedSubject()`（匹配 `tags + URL + 作者名`）、`StockImageMatcher::violatesCrossDomainGuard()`（按当前站垂类词表动态放行，防非目标领域拉出眼影/理发/博物馆/商场扶梯/硬币/角磨机/磁带/太阳镜/雪景）与中心 70% 亮度检测（拦纯黑帧），并用 `StockImageMatcher::scoreCandidate()`（第一标签命中主题 + 密度 + 垂类上下文）选封面，防边角标签偏门图抢占封面位；
     3. **同站全局零重复**：选图与按题搜图时合并排除全站已有文章占用的封面与正文图路径，并按 `StockImageMatcher::sourceUrlSlugPrefix()` 拦同摄影师同批连传孪生图（`-1412227/-1412228`）；并发拉图加 `source_url` 原子锁、本地回退加短时占位锁；
     4. **正文插图宁缺毋滥**：优先取同次搜索的第 2 张全站未用贴题图（零额外 API 请求），其次仅取本地池全站未用且标题强命中图；找不到第 2 张贴题图时正文直接留白，**严禁硬塞无关工具/泛图凑数**；
     5. **批量补池子查询均分 + 入库/巡检严格幂等**：按栏目批量补池时各子查询设均分上限（`ceil(target / queries)`）防单查询吃满整栏；`alt` 经 `StockImageMatcher::formatAlt()` 优先保留命中主题词与垂类词，图说不用文章标题；入库守卫与巡检清理必须共享同一套规则（同时保护已发布文章正引用的按题现搜图），**必写「二次巡检 0 检索 / 0 误删 / 0 改动」幂等单测**；
     6. **上线验收必抽查实图**：除 HTTP 200 与 `alt` 文本外，必须统计全站封面+正文合并槽位唯一率并抽看 3–5 张真实渲染图确认图文一致。
6. **发布后 7 / 28 / 90 天 GSC 复盘**：按主题、来源类型与文章形态分组核查索引率、展示、点击与真实查询词——未索引先排技术与重复；有展示低 CTR 改标题；有点击低停留查导语与增量；大面积无表现则回退收紧选题准入门槛与信源池。

**闭环治理与存量批量原地重改写原则**：发现新口癖或低索引来源后，同步更新「Prompt 禁用 + 门禁词表 + 信源权重」。对存量老稿执行批量重改写时，必须守住 4 项实操硬约定：
1. **零 404 原地更新 + 可回滚快照**：严格锁定 `id / section_id / slug / published_at / status` 不可变；在事务内先写入 `before_batch_rewrite` 旧文完整快照再原地更新，失败/拒稿绝不触碰原稿；查重/反模式全链路加 `whereKeyNot($article->id)` 排己。
2. **先去重精简 + 延后快照清理**：全量入队前先按单源上限精简历史重复专题，并提前延后关联 `source_items.purge_at`（如 `+14` 天），防定时清理任务在批次中途冲掉原文快照。
3. **1+1 双轨真机冒烟前置**：大批量入队前必先跑 1 篇突发新闻 + 1 篇科普/长文 `--sync` 真机冒烟，验证 AI 网关参数兼容（如 `frequency_penalty`）、终审 JSON 完整度及领域门禁误杀。
4. **并发度匹配网关长响应承载力**：异步并发须观察 `cURL error 28`（120s 超时）与截断报错；一旦出现批量超时立即回退至 **8–12 并发**，避免盲目拉满导致无效重跑。

---

## 五、存量项目改造核对清单

改造 `evnews`、`financewire`、`homeguide`、`newsflow` 等已有改写站点时，按收益从高到低依次核对：
- [ ] **选题准入、补强隔离与选题均衡**：`min_source_words` 调至 `350`；综合源 `lock_category = false` 并配派发期软栏目限流；增加主域名/单品牌日上限（≤ 3）、7 天同品牌+专有词冷却及科普按 `type` 交替轮询；**严格隔离一手事件补强（`2–8` 条）与通用官媒百科（仅涉口径边界时按需引入且 `≤ 3` 条）**，大纲筛选与 `gain_proof` 仅强绑一手/独立多源，根治上游强贴百科导致下游 `generic_filler` 拒稿死循环。
- [ ] **自然导语、裸文本 `<p>` 防护与意图驱动去模具**：新闻/分析支持 `lead_html` 导语并移除 `section_word_target` 机械均分；组装层自动将裸文本按空行包 `<p>`；按事实密度与是否有结构化规格分档（`news` 按主新闻事实数 `primaryFactCount` 定档为 `<14: 400/520 (revisable 300)` 与 `>=14: 500/650 (revisable 350)` 并配专属 2–3 节新闻倒金字塔大纲；科普/指南维持 `550–900` 词，无规格 `<=22` 事实硬裁剪 ≤3 节；仅 `comparison` 且 `$specCount >= 2` 走 `spec_comparison`；透传准确 `search_intent`；清理 Planner 里的 `1000-word` 与 `supplied data`）；废弃跨站雷同 7 版式与全站必出三件套。
- [ ] **跨篇多样性闭环、分频道静态人设与分阶段采样**：保持 `system` 静态且 ≥ 1024 tokens（内含静态分频道编辑人设，由 `user.section` 激活）；文章表落库 `search_intent / article_format / structure_signature`，向 `user` JSON 注入近期 `recent_h2_samples / avoid_title_patterns / layout_rhythm`；分阶段设置采样参数（抽取/终审 `~0.2`、生成 `~0.55 + frequency_penalty ~0.15`、修订/元数据 `~0.35`）。
- [ ] **破除新式合规免责八股与原创防误报**：在既有 `MISSING_INFO_META`（阈值=1）、复数/夹词版 `STOCK_PHRASES`、`PROMPT_LEAK`、`originality()` 多源汇总 + 专名归一、单篇 8-gram ≥3 次（剔除 `<table>` + 块标签补 `\n`）及区间/`+/-plus` 数字核对基础上，增补 `the outlet/publication`（阈值=1）、克制版归因动词密度、否定式 H2 扎堆（≥2）与高频 `For buyers/owners...` 末段轻量检测。
- [ ] **单源衍生全站上限与防串题**：科普写稿优先仅抓选题指定 URL；Planner 强制单条参考 URL 同栏目 ≤ 2–3 篇、跨栏全站 ≤ 4 篇，传**最新倒序** `existing_titles`。
- [ ] **双修订配额 + 纯元数据 3 选 1 + 校准版独立终审**：拆分为 `$gateRevised`（常规 ≤1，仅剩轻量措辞且词数达标、无数字/原创硬伤允许 ≤2 次定向块清理）与 `$verifyRevised`（严格 ≤1），纯元数据问题（如标题支撑/标题句式撞车/摘要超界）允许走 3 选 1 轻量修复不阻断整篇；终审校验 `accuracy ≥ 4`、`attribution ≥ 3`、`information_gain ≥ 3`（新闻凭事实边界/数字/时间线即达标，不强迫硬贴决策框）；修重复时封顶 `target_words` 并透传 `current_words`。
- [ ] **双轨配额统一锁控、存量随机滴灌与动态 UA**：常青专题纳入 `daily_limit` / `section_daily_cap` 三层拦截（派发/AI 前预检/事务锁）并受发布总开关约束；存量迁站采用 `draft` 库存 + 首日配额锁 + 随机时刻滴灌（解耦 AI 暂停开关，放稿即刷 Sitemap）；采集器与图库拉取 `User-Agent` 统一动态读取 `config('app.url')`。
- [ ] **免版权配图复用 `StockImageMatcher` 与全站零重复**：升级 `inova/nova-rewrite >= 1.5.0`，按文章主题现搜优先（Pixabay + Commons）+ 主标签/垂类上下文排序 + 跨垂类自动守卫 + 同站封面/正文全局零重复 + 正文图宁缺毋滥；补齐「入库后二次巡检 0 误删」幂等单测并在上线前抽查实图。

---

## 六、高价值 / YMYL 单篇精编工作包（人机协作模式）

日常批量资讯走上述自动化流水线；对于**高风险 YMYL（金融产品、投资建议、重大监管/安全/医疗/未决指控）或核心 Pillar 长文**，不建议无人值守自动直发，可按 SOP 分阶段产出可审查中间稿并由人工打开核对一手链接后发布：
1. `01_topic_assessment`（选题 100 分评分与增量机会）→ 2. `02_source_register`（A/B/C/D 来源分级与可打开 URL）→ 3. `03_fact_sheet`（五类事实表 + 冲突/未知清单）→ 4. `04_seo_brief`（搜索意图、关键词与 SERP 前 5–10 差距）→ 5. `05_article_outline`（文章角度与 H2/H3 大纲）→ 6. `06_draft`（AI 初稿）→ 7. `07_fact_check`（逐句风险表：Critical/High/Medium/Low）→ 8. `08_final_article`（终稿与页面 SEO 元素）→ 9. `09_publish_scorecard`（100 分终审决策卡与人工签发）→ 10. `10_performance_review`（7/28/90 天数据复盘，完整对齐 SOP 附录 A/B）。
