# 门禁阈值、词表与防误报正则参考

本参考汇总经生产实战校准过的门禁阈值、AI 口癖词表、防误报正则、Reviser 英文指令范本与巡检指标。

---

## 一、统一门禁阈值基线（建议首轮 `observe` 模式校准后再 `enforce`）

| 维度 | 参数键 | 推荐基线 | 可修 (`fixable`) | 校准依据与注意事项 |
|---|---|---|---|---|
| 单源 8-gram 重合率 | `shingle8_per_source` | `0.03` (3%) | 是 | 核心防线；豁免原样引语后，合规稿通常 ≤ 0.6% |
| 全源并集 8-gram | `shingle8_union` | `0.05` (5%) | 是 | 防止从多个来源各抄一段拼成一篇 |
| 单源 5-gram 重合率 | `shingle5_per_source` | `0.12` (12%) | 是 | 机构/标准/法规全称会推高该值，必须配合 `exempt_phrases` |
| 最长连续相同词数 | `max_common_run` | `12` | 是 | 实测法定/技术定义常达 11 词（改写有失准风险），用 12 替代 10 |
| 来源标题相似度 | `source_title_similarity` | `60` | 是 | 科普与参考页主题词同源常落 55–62，交 Reviser 换标题即可 |
| 站内近期 8-gram 自重复 | `self_shingle8` | `0.08` (8%) | 是 | 对比同栏目/同标签近 30 天最多 100 篇正文 |
| 站内近期标题相似度 | `site_title_similarity` | `80` | 是 | 写前预筛可用 70（成本低），写后门禁用 80（防误拒浪费） |
| 前置素材最小词数 | `min_source_words` | `350`（配合动态篇幅） | 采集前拦截 | 从旧 `600` 下调，防 450–550 词高密度快讯/公告被误杀；综合媒体源 `lock_category = false` |
| 叙事正文字数下限 | `dynamic wordBudget` | `news` `<14` 主事实 `400/520`（`revisable = 300`），`>=14` 主事实 `500/650`（`revisable = 350`），全局防薄页 `MIN_WORDS = 400`；无规格科普 `550/650/700`（target `700/800/900`）；多规格对比 `800–900` | 否（低于可修线硬拒） | `inverted_brief` / `impact_analysis` 支持 `lead_html` 导语 + 非对称 H2（禁用 `section_word_target` 机械均分）；快讯使用专属 2–3 节新闻倒金字塔大纲（5 套轮换）；科普无规格且 `<=22` 事实硬裁剪至 ≤3 节，写稿 `min_words` 加 **+50** 余量；官方补强严格区分一手事件源（`2–8` 条）与通用法规百科（仅涉口径边界时按需引入且 `≤ 3` 条，大纲与 `gain_proof` 不强绑通用百科），严禁全站硬凑 1000+ 词 |
| 选题准入评分 | `selection_score` | `>= 65`（`65–79` 须有外部增量，`>= 80` 优先） | 写前淘汰 | `< 65`、纯单一二手观点或 `65–79` 单源无一手/数据/多源增量时跳过（高密度一手/官方硬新闻如 `>= 75` 且主源独立事实充沛可放行并交终审把关）；`EXTRACT` 低分仍保留 `section` 防日志失明 |
| 选题均衡与跨天防撞题 | `host_cap / brand_cap / cooldown` | 主域名 `≤ 3`/日、单品牌 `≤ 3`/日、同品牌+专有词冷却 `7` 天 | 写前调度 | 非锁定综合源做派发期软栏目限流（未满回补）；抓全文前做标题+摘要语义预筛，同品牌冷却须剔除地区/泛词并放行明显不同事件大类（如召回 vs 充电升级）；科普按 distinct `type` 分别取最早 N 条合并轮询，禁单查询 `limit` 被旧类型积压占满 |
| 分阶段采样参数 | `temperature / frequency_penalty` | 抽取/终审/规划 `0.2`；生成 `0.55` + `fp 0.15`；修订/元数据 `0.35` | 网关配置 | 打破全阶段单一低温导致的句式收敛，环境变量可配；`system` 保持逐字节静态保缓存 |
| 缺料元评论 / 二手元引用 | `MISSING_INFO_META` | 命中 `>= 1` 即拦 | 是（轻量措辞允许 ≤2 次） | 初稿出现 1 处即拦截，勿设 2 留到修订后炸雷；Writer/Reviser 附正面改写示范，防把一条否定句改写成另一条 |
| 元报道腔与转述动词密度 | `META_OUTLET` / `attribution_density` | `the outlet/publication` `>= 1`；归因动词 `> 3.5/百词且 ≥ 14 次` 或同段连续 3 句归因起手 | 是（轻量措辞允许 ≤2 次） | 克制阈值防误杀：同源单节首句交代归因后用自然叙述句承接 |
| 否定留白式 H2 / 机械决策收尾 | `negative_h2` / `formulaic_closer` | 单篇否定式 H2 `>= 2`；末段 `For buyers/owners...` 且近 5 篇已发 `>= 2` 篇同款 | 是（轻量措辞允许 ≤2 次） | H2 须正面概括本节核心事实；依赖近期已发数据库的跨篇软门禁（如 `formulaic_closer`、标题句式集中）**仅挂在写稿/修订闭环**，严禁挂在终局落库硬门禁或批量 `regate`，防多 Worker 并发落库与历史重检误杀 |
| 单篇同 8-gram 重复 | `self_repeat_8gram` | `< 3` 次（剔除 `<table>`） | 是 | 仅扫叙事正文（防汇总表误杀），专抓跨段复读车速/费率/版本清单 |
| 独立终审硬门槛 | `accuracy / attribution / information_gain` | `>= 4` / `>= 3` / `>= 3`（0–5 分），`max_tokens >= 4500` | 达标且仅 `<=2` 条轻修允 2 次，`critical` 硬拒 | 拆分 `$gateRevised`（常规 ≤1；仅剩轻量措辞且词数达标、无数字/原创硬伤时允许 ≤2）与 `$verifyRevised`（低分/`high`/`unsupported` 严格 ≤1；评分全达标、非高风险且仅剩 `<= 2` 条 `scope/phrasing/clarity/repetition/attribution/headline` 时允第 2 次）；终审仅 `headline` 与修订后纯元数据异常均自动走 **3 选 1 轻量修复**不阻断整篇；删改 `unsupported/scope/repetition` 时允许收紧至 `$floor` |
| 导语长度区间 | `dek_min` / `dek_max` | `110` / `170` | 是（元数据修复） | 提示词给更窄区间 `120–145`，留出上下容差，避免因略超字数拒掉整篇 |
| 标题长度与句式集中 | `title` / `avoid_title_patterns` | `20–110` 字符（推荐 `50–70`）；近期高频句式超线触发改写 | 是（3 选 1 元数据修复） | 近 15 篇冒号式、`"How "` 开头或同一高频动词（`Adds/Targets/Reports/Offers`）占比超线时，仅在写稿闭环触发单次轻量标题 3 选 1 改写（配额须与终审 `headline_check` 修复独立，避免耗尽终审元数据修复机会），不重跑正文 |
| 套话最大命中数 | `filler_max_hits` | `3` | 是 | ≥ 3 处触发 Reviser，重点清理集中式套话 |
| 空泛段落占比（新闻） | `vague_paragraph_share` | `0.30` (30%) | 是 | ≥40 词段落中无数字、无专名且无归因的比例 |
| 骨架 H2 原文照抄 | `template_h2` | `0` | 是 | 将 `structures` 模板标题小写归一化集合与正文 `<h2>` 精确比对，命中即要求按真实实体重写 |
| 单源专题衍生上限 | `max_per_source` | 同栏 `≤ 2–3` / 全站 `≤ 4` | 规划前拦截 | 统计 `pending + queued + published` 中单条 `reference_url` 出现次数，超限即移出候选池；科普写稿优先仅抓选题指定 URL |
| 结构底线与 `<p>` 防护 | 缺 `<h2>` / 缺合规来源 / 幻觉 `[[DATA:n]]` / 零 `<p>` 裸文本 | — | 缺 `<h2>`/来源/幻觉块硬拒；裸文本组装层自动包 `<p>` + 门禁兜底 | 组装 `lead_html` 与各节 `body_html` 时按 `\R{2,}` 自动把裸文本包进 `<p>…</p>`；包含 `<h1>`、H3 在 H2 前、漏 `[[DATA:n]]`、科普缺表/示例属**可修** |

**不可少的三项原创度前置处理**：
1. **官方机构与标准全称归一 / `exempt_phrases`**：在分词计算 5-gram、8-gram 与最长公共串前，将领域官方机构与标准全称统一归一为简称（如 `National Highway Traffic Safety Administration` → `NHTSA`、`Environmental Protection Agency` → `EPA`、`Department of Energy` → `DOE`、`Insurance Institute for Highway Safety` → `IIHS`、`Federal Motor Vehicle Safety Standards` → `FMVSS`、`Alternative Fuels Data Center` → `AFDC`、`National Electric Vehicle Infrastructure` → `NEVI`、`North American Charging Standard` → `NACS`、`Society of Automotive Engineers` → `SAE`）或用 `exempt_phrases` 替换成单 token，防止正常引述官方机构/法规全称被判抄袭。
2. **多源一次遍历汇总（`originality()`）**：遍历全部来源时累计每个超标源的 8-gram（>3%）、5-gram（>12%）、13-gram 命中及跨源并集 8-gram（>5%）到同一 `$offending` 集合后统一返回一次反馈，**严禁遇首个超标源即 `return`**（避免修订完第一源后又撞第二源耗尽配额）。
3. **引语豁免 (`withoutQuotes`)**：比对正文与来源前先剥除允许的原样引语；须先解码 HTML 实体、剥标签、统一弯直引号（`“”‘’` → `""''`），并去掉首尾引号与末尾标点（容忍 `"discipline,"` 与 `"discipline."` 差异）。

---

## 二、现代 AI 口癖与套话分层词表

### 第一层：经典 AI 套话（必禁）

```php
'in a significant development',
'it remains to be seen',
'navigate the landscape',
'navigating the landscape',
'delve',
'in conclusion',
"in today's fast-paced",
"in today's world",
'ever-evolving',
'it is worth noting',
'it is important to note',
'only time will tell',
'game-changer',
'groundbreaking',
'seamlessly',
'robust',
'a testament to',
'in the ever-changing',
'in the realm of',
'needless to say',
'without a doubt',
'at the end of the day',
'stay tuned',
'buckle up',
```

### 第二层：现代模型防御性对冲口癖（含复数变体）

模型被严格要求“不编造、不做预测”时，会自动退化成下面这组防御套话（须用正则覆盖复数 `do not / themselves` 与 `says nothing by itself`）：

```php
// 合并进 STOCK_PHRASES 正则
'that distinction matters',
'the practical question is',
'do(?:es)? not,?\s+by (?:itself|themselves)',
'say(?:s)? nothing,?\s+by (?:itself|themselves)',
'there is no basis',
'should not be treated as',
'is only one part of',
'is not a promise that',
```

### 第三层：万能对比套句（含夹词变体，正文与 H2 均高发）

```php
// 覆盖 "answer different planning questions" 等夹 1–2 个形容词的变体
'answer different(?:\s+\w+){0,2}\s+questions',
'serve different(?:\s+\w+){0,2}\s+purposes',
'measure different(?:\s+\w+){0,2}\s+things',
```

### 第六层：AI 律师腔缺料元评论与新式合规免责八股（轻量块级门禁）

```php
// 1. 缺料元评论与二手报告元引用（命中 >= 1 次即拦截）
private const MISSING_INFO_META = '/\b(?:the\s+reported\s+(?:details|facts|figures|information)\s+do(?:es)?\s+not|the\s+available\s+(?:information|data|details|facts|figures|report)\s+do(?:es)?\s+not|the\s+cited\s+(?:information|data|figures|report|source|study)|(?:the|this|that)\s+(?:available\s+|cited\s+|reported\s+)?(?:report|information|data|source)\s+(?:do(?:es)?\s+not|doesn\'t|describes|identifies(?:[^.!?]|\.\d){0,80}\bbut\s+do(?:es)?\s+not)|(?:they|it|these\s+(?:figures|details|numbers|results)|those\s+(?:figures|details|numbers|results))\s+do(?:es)?\s+not\s+(?:establish|isolate|quantify|prove|explain|specify|indicate|show))\b/i';

// 2. 元报道指代腔（命中 >= 1 次即拦截；拆开 outlet 与 publication 防误杀充电/电气文中的"插座 the outlet does not support..."）
private const META_OUTLET = '/\bthe\s+outlet\s+(?:reports?|notes?|says?|said|states?|adds?|describes?|does\s+not\s+(?:specify|confirm|say|report|provide|disclose|state|identify|establish|indicate|include|mention))\b|\bthe\s+publication\s+(?:reports?|notes?|says?|said|states?|adds?|describes?|does\s+not)\b/i';

// 3. 否定留白式 H2（单篇命中 >= 2 个 H2 时拦截）
private const NEGATIVE_H2 = '/,\s*not\s+\w|\b(?:is|are)\s+not\s+(?:a|an|the)?\s*\w|\b(?:without|no|unconfirmed)\b/i';

// 4. 机械读者决策框收尾（仅挂在写稿/修订闭环，严禁挂在终局落库门禁或批量 regate 防并发/历史误杀；近 5 篇已发 >= 2 篇同款末段时触发轻量修订）
private const FORMULAIC_CLOSER = '/^For\s+(?:US\s+|U\.S\.\s+)?(?:buyers|owners|drivers|shoppers|fleets|consumers|investors|readers)\b/i';
```

**归因动词密度检测（克制阈值与防误报）**：统计叙事正文（剔除 `<table>`）中明确报道动词（`/\b(?:reports|reported|says|said|stated|notes|noted|according to)\b/i`——**严禁匹配 `state/states/report/note`**，防 `solid-state`、`United States`、`state of charge`、`release notes` 等高频名词误杀）出现频次，仅当 **每百词 > 3.5 次且总数 ≥ 14 次**，或**同一段落内连续 3 句以归因句式起手**时才触发轻量措辞块级修订。

### 第四层：自我引用式内链句（正则拦截，按站点名参数化）

模型不加约束时，几乎会在每篇放内链的段落里写出 `"FinanceWire has explained…"` 或 `"see this guide to…"`：

```php
$site = preg_quote(mb_strtolower($siteName), '/');
$selfRefPattern = "/\b{$site}(['’]s (guide|explainer|explanation|overview)|\s+has (also )?explained)\b|\b(as (described|explained|laid out) in|see) this guide to\b|\breaders can also consider\b/u";
```

### 第五层：空洞开场白与模糊无来源归因（SOP 9.1 & 9.2）

```php
// 导语与首段禁止空洞开场白
private const BOILERPLATE_OPENING = '/^\s*(in recent years|a major development|in the rapidly evolving|as .+ become increasingly|when it comes to)\b/i';

// 禁止无具体来源的模糊归因
private const VAGUE_ATTRIBUTION = '/\b(experts say|analysts believe|industry insiders say|observers note|many (drivers|buyers|readers|investors) wonder)\b/i';

// 禁止模板前缀 H2
private const STOCK_H2_PREFIX = '/^(the short answer|quick overview|what it is|key takeaways)\s*:/i';
```

---

## 三、防误报核心正则清单

### 1. 指令泄露检测 `PROMPT_LEAK`

```php
// 正确：带明确指代结构才判泄露（含 "supplied here" / "provided here"）
private const PROMPT_LEAK = '/\b(in|from|among|within|across|of) the (supplied|provided)\b|\bthe (supplied|provided) (data|figures|material|facts|information|sources?)\b|\bthe inputs? (provided|given|supplied)\b|\b(?:supplied|provided)\s+here\b|\bfact sheet\b|\bdata block\b|\bas an ai\b/i';
```

**为什么这样写（踩坑教训）**：
- ❌ 不要匹配裸 `"the input"`：区块链/工程文常写 `"transaction input"`、`"power input"`。
- ❌ 不要匹配裸 `"supplied"` / `"provided"`：正常英文会写 `"agencies supplied information"`、`"the lender provided financing"`；必须要求前面有 `the`。
- ❌ 不要匹配裸 `"material"` / `"listed"`：电池材料（`cathode material`）、上市/挂牌（`listed vehicles`）会大面积误杀。

### 2. 空值与模板残留 `PLACEHOLDERS`

```php
private const PLACEHOLDERS = '/\b(None|null|undefined|NaN)\s+(percent|%|billion|million|points?|miles?|mi|km|kWh|kW|mph|hours?|minutes?)\b|(?:^|[:(\[]\s*)undefined\b|\bTODO\b|(?i:lorem ipsum)|\[(insert|source|citation)[^\]]*\]|\{\{|\}\}/';
```

**放行反例**：正常英文 `"None of the lenders..."`、`"the deadline remains undefined"` 不会误杀；`"None miles"`、`"[insert source]"`、`"{{value}}"` 会被精确拦下。

### 3. 第一人称实测 `FIRST_PERSON`

```php
// 按垂类保留高风险动词，避免误杀间接引语之外的正文
private const FIRST_PERSON = '/\b(we|our team|our editors|I)\s+(tested|reviewed|analyzed|drove|test-drove|measured|owned|spoke with|interviewed|visited|spent a week)\b/i';
```

### 4. 拒答检测 `REFUSAL_MARKERS`

预处理必做：`html_entity_decode` → `strip_tags` → **弯撇号转直撇号 `str_replace('’', "'", $text)`** → 转小写合并空白。

```php
$refusalMarkers = [
    "i can't help", 'i cannot help',
    "i'm sorry", 'i am sorry',
    'unable to assist', 'outside my capabilities',
    'as an ai assistant', "i can't complete", "i cannot complete",
    'i need to see',
];
```

### 5. `NumberCheck`（数字防幻觉关键边界）

只核对带明确量纲的数值（货币 `$`、百分比 `% / percent / percentage points`、基点 `bp / bps`、规模词 `million / billion / trillion`、倍数 `x / times`，或按垂类加 `miles / kWh / kW`）及 `since/in/from/as of + 年份`：
- 扫描正文前先剔除 `<aside class="example">…</aside>`；
- 先剔除专有编号术语（如 `401(k)`、`529 plans`、`8-K`、`10-K`、`S&P 500`、`Form \d+`、`Section \d+`、`Q[1-4]`、`24/7`、序数词 `1st/2nd` 及各行业型号代号）；
- 从事实卡文本提取允许数字前，先剔除 `YYYY-MM-DD` 与 `Oct 19, 2023` 这类完整日期，防止日期日号 `19` 误放行正文里的虚假百分比 `19%`；
- 通用数字正则不要把弯/直单引号 `’'` 放进尾随单位字符集（分钟数 `89'` 应由独立分支匹配），防止年份所有格（`2027’s`、`2026's`）被误抓为 `2027’` 触发误报；
- 数据块数值列允许两数之差（如 `4.2% - 4.1% = 0.1` 个百分点），但必须跳过首列日期与 `As of` 列；
- **支持 `+/-plus` 修饰与区间两端数字**：官方文本常见 `60+ miles`、`60-plus miles`、`15 to 60+ miles`、`15 to more than 60 miles`、`25–40 kWh`、`$35,000–45,000`，须同时提取两端数字与同一单位（注意用 `plus(?=\s+(?!a\b))` 避免 `plus a` 被误匹配为安培 `a`）：
  ```php
  $plus = '(?:\+|-plus|\s+plus(?=\s+(?!a\b)))?';
  $rangeQual = '(?:(?:more than|over|up to|under|about|nearly|around)\s+)?';
  // 单位后缀区间：($number) to/– ($rangeQual)($number)($plus) ($UNITS)
  // 货币前缀区间：($|USD|...) ($number) to/– ($rangeQual)($|USD|...)? ($number)
  ```
- **单篇自重复与分句清洗**：剥 HTML 标签前对 `</h[1-6]> / </p> / </li> / </td> / </th> / </tr> / </blockquote> / </aside>` 补 `\n`，避免 H2 或表格单元格粘连成一整句；单篇自重复检查（8-gram 唯一率 `<80%` 与单 8-gram 重复 `>=3` 次）须剔除 `<table>...</table>` 仅查叙事正文，对来源与站内旧文仍查完整含表正文；
- 匹配容差：`max(0.051, abs($allowed) * 0.01)`，允许合理四舍五入与单位换算（如 `0.25%` ↔ `25 bps`、`1.5 billion` ↔ `$1,500 million`、`€30m` ↔ `€30 million`）；
- **4 项经生产实证的高频防误杀（仅扩证据侧允许集，绝不放宽反篡改）**：
  1. **英文数词兼容**：证据侧英文基数词 `zero–twenty`（如 `"nine of 19 goals"`）同步产出对应阿拉伯数字 token（`9`）放入允许集；
  2. **费用/条款前后置语序双向互认**：如 `"performance bonuses of up to €40m"` ↔ `"€40m in bonuses"`、`"guaranteed fee of £50m"` ↔ `"£50m guaranteed"`，同时以互斥类别标签（`:bonus` / `:guaranteed` / `:upfront`）严防篡改（禁止把 `bonuses` 写成 `guaranteed`）；
  3. **省略单位的年龄与序数时刻**：证据侧兼容 `"is/was/turns 28"` 及**保留逗号原文**中的同位语 `", 22,"`（如 `"Fernandes, 22, joined"` ↔ `"22-year-old"`），以及 `"in the 90th"`（`1–130`）↔ `"90th minute"`（排除 `"in 4th place"`）；
  4. **含数字的垂类专名与媒体品牌名豁免**：`EXEMPT_TERMS` 纳入高频含数字媒体/联赛名（如 `Football365`、`365Scores`、`bet365`、`90min`、`Ligue 1`、`Bundesliga 2`），防止媒体名中的数字被当未核实数值误杀。

---

## 四、给 Reviser 的英文 `fix` 指令范本

每条可修 issue 必须给 Reviser 一条**可执行的英文指令**（包含精确目标值，不要只传中文报错信息）：

| 问题类型 | `fix` 英文指令模板 |
|---|---|
| `overlap_sentence` | `This sentence repeats wording already published elsewhere. Rewrite it completely with a new sentence structure and your own words, keeping the facts. Do not delete it and do not just swap synonyms. Quotes from "quotes" may stay verbatim.` |
| `self`（站内自重复） | `Several passages repeat stock phrasing from earlier articles on this site. Vary the wording and sentence structure throughout.` |
| `number`（未核实数字） | `The figure "{raw}" is not in facts or data. Remove it or use the exact figure given there; do not compute new totals.` |
| `title`（长度异常） | `The title has {len} characters; rewrite it to 50–70 characters.` |
| `title`（标题相似） | `The title is too close to an existing headline ("{similar}"). Write a clearly different 50–70 character title.` |
| `dek`（导语长度异常） | `The dek has {len} characters; rewrite it to 120–145 characters (must stay within {min}–{max}).` |
| `data_block`（漏占位符） | `Insert the placeholder [[DATA:{n}]] on its own line where that table belongs and discuss what it shows.` |
| `structure`（科普缺元素） | `Add either a concise HTML comparison <table> (with <thead> and <tbody> using only verified facts) or a clearly labelled <aside class="example">…</aside> worked example without shrinking the prose.` |
| `leak`（提示词泄露） | `Remove boilerplate/forbidden phrasing ("{matched}"), invented interviews, links, and placeholders; write strictly as a publication.` |
| `template_h2`（骨架照抄） | `Do not copy template <h2> heading "{heading}" verbatim; rewrite every <h2> for the actual entities or topic in evidence.` |
| `filler`（套话超标） | `Remove AI cliché or hedging phrasing ("{matched}") and replace with direct factual reporting.` |
| `filler`（自我引用内链） | `Remove sentences about {site} itself ("{site} has explained…", "{site}'s guide to…"). Keep the link, but place it inside a sentence that states a fact.` |
| `boilerplate_opening`（空洞开场） | `Open directly with the concrete event, finding or reader decision instead of a generic preamble. Found: "{matched}".` |
| `vague_attribution`（模糊归因） | `Replace vague anonymous attribution ("{matched}") with the specific named source or omit the claim.` |
| `low_value`（信息增量不足） | `Replace generic filler with unused verified facts, operating conditions or concrete decision bounds that add value beyond a single summary.` |
| `template_tone`（模板腔） | `Rewrite template-sounding headings, openings or transitions into direct, specific prose.` |

| `missing_info_meta`（缺料元评论） | `Remove meta-commentary on missing source details ("{matched}"); omit absent details cleanly and state only the verified scope.` |
| `meta_outlet`（元报道腔） | `Replace abstract source references ("the outlet" / "the publication") with the specific named agency, company or news organization, or state the verified fact directly.` |
| `attribution_density`（转述动词扎堆） | `Reduce repetitive reporting verbs ("says/reports/notes"): establish the source once at the start of the paragraph or section, then state confirmed details in direct prose.` |
| `negative_h2`（否定留白式 H2 扎堆） | `Rewrite negative-disclaimer <h2> headings ("{headings}") into affirmative, fact-led headings stating what the section covers.` |
| `formulaic_closer`（机械读者决策收尾） | `Replace the stock "For buyers/owners/shoppers…" closing sentence with a concrete verified milestone, condition or technical detail from the facts.` |
| `repeat_8gram`（单篇反复复读） | `The same phrase or data point is repeated 3+ times across narrative sections; state each figure or caveat once and replace later repetitions with distinct supported details.` |

**Reviser 双配额、终审分流与词数双向护栏**：终审 `VERIFY` 调用 `max_tokens >= 4500` 防长科普 JSON 截断。拆分 `$gateRevised`（常规 `≤1`；当正文词数 `>= floor`、无未核实数字与原创度重叠、仅剩 `MISSING_INFO_META / META_OUTLET / attribution_density / negative_h2 / formulaic_closer / STOCK_PHRASES / PROMPT_LEAK / BOILERPLATE_OPENING / VAGUE_ATTRIBUTION` 等轻量措辞问题时，允许至多 `2` 次定向块清理）与 `$verifyRevised`（低分/`high`/`unsupported` 严格 `≤1`；评分全达标且仅剩 `<= 2` 条 `scope/phrasing/clarity/repetition/attribution/headline` 时允许第 `2` 次）；终审仅 `headline` 修复或正文修订后仅剩纯元数据问题时自动走 **3 选 1 轻量修复**，不丢弃已通过正文；修 `unsupported / scope / repetition / low_value` 且原稿已达底线时接受阈值允许收紧至 **`$floor`**，并封顶 `target_words = max(floor, min(target, current_words))` 防反向越修越长，其余修订接受阈值写为 `new_words >= max(min_words, floor(old_words * 0.90))`（不要硬写 `>= old_words`）。

---

## 五、批量质量巡检量化检查线

每次巡检（建议按最近 100–200 篇或近 30 分钟窗口切片）核对以下 5 项：

1. **高频 4-gram**：剔除站点正常机构专名后，单类模板化 4-gram 在抽样文章中的出现比例应 **< 5%**；若某新短语突然出现在 > 10% 文章中，立即列入 `filler` 词表与 Prompt 禁令。
2. **标题、H2 与新式八股多样性**：
   - `"X: Y"` 冒号式标题占比建议 **≤ 20%**；
   - `"How to…"` 占比建议 **≤ 20%**；
   - 直陈式标题占主体（**≥ 60%**），且单一高频标题动词（如 `Adds/Targets/Reports/Offers`）不得长期垄断；
   - 否定留白式 H2（`X, not Y`）、元报道腔（`the outlet/publication`）与末段 `For buyers/owners...` 占比应维持低位（建议 **< 15%**）。
3. **篇幅、节奏与结构签名去模具分布**：结合落库的 `search_intent / article_format / structure_signature` 检查——叙事字数应随事实密度自然拉开（如 500–1400 词，避免 90% 扎堆单一区间）；新闻/分析须具自然导语（严禁全站 100% 无导语 `<h2>` 起手）；各 H2 节长自然起伏（警惕 CV < 0.20 的等权切块）；纯 `<h2>+<p>` 文字墙占比不宜长期超过 **60%**；`short_answer / quick_answer`、`faq`、`<table>`、`<aside>` 按搜索意图自然出现（严禁全站 100% 标配同一套三件套或 `faq` 锁死 4 条）。
4. **跳过与拒稿归因**：
   - `insufficient_facts` / `low_selection_value` 突增 → 排查信源是否普遍薄内容或纯二手转载，优先替换一手/高质源而非降门槛；
   - 泄露类拒稿突增 → 排查 `PROMPT_LEAK` 是否误杀行业常规词；
   - 重合类拒稿占主流 → 排查 `FactExtractor` 摘要是否仍抄了原文句式，或 `exempt_phrases` 是否缺领域专名。
5. **同源复读与配图审计**：
   - 按 `section + 排序后的 reference_urls` 分组统计，确认无单组超过 **2–3 篇** 的“一鱼多吃”灌水；同时抽检共用参考页文章未复读属于其他子主题的规则段落；
   - 自动配图额外检查 4 项：(1) 中心 70% 区域采样平均亮度 `< 22` 或暗像素 `≥ 80%` 的纯黑夜空帧一律拒收；(2) 并发拉图对 `source_url` 加 60s 原子下载锁、本地 LRU 回退加 90s 原子占位锁；(3) 屏蔽合成/AI 图正则须同时校验 `tags + URL + 作者名`（拦截 `ai-generated`、`digitalartist`、`phone/smartphone`、`fantasy/flame` 等）；(4) **图说 (`caption`) 使用主标签名或中性场景词而非文章标题**（防止图被复用时图说张冠李戴）。
6. **发布后 7 / 28 / 90 天 GSC 索引与表现复盘（SOP 13.1）**：
   - **未索引**：先查 robots、canonical、sitemap、抓取预算与站内重复页，勿直接归因单篇文案；
   - **有展示、低 CTR**：检查标题是否准确传达核心实体与读者收益，对照 SERP 前 5 名结果；
   - **有点击、低参与**：检查导语是否兑现标题承诺、正文是否有实质增量；
   - **批量无表现**：回退复查整站选题准入分档、单源比例、跨站模板指纹与信息增量门禁。
