---
name: "okf-packager"
description: "将卫星/航天任务长文档整理为 OKF v0.1 bundle（先生成 manifest，再按需逐个生成 concept）。当你需要批量整理新文档并保持高准确率时调用。"
---

# OKF Packager

## Goal

将单篇长文档整理成符合 OKF v0.1 的知识库 bundle（directory of .md files），并采用严格两段式工作流：

1. 先输出 manifest.yaml（规划，不写任何 concept 正文）
2. 再基于 manifest，按需逐个生成 concept 的 .md（避免一次性批量生成导致准确率下降）

在进入 LLM 处理前，必须先执行“非 AI 清洗步骤”，去除页头导航、页脚版权、参考文献标记等噪声，仅保留正文 + 标题 + 表格 + Figure caption。

## OKF v0.1 Hard Rules

- Bundle 形式：目录 + 一组 .md 文件；每个 concept 一个文件
- 每个 concept 文件：YAML frontmatter + markdown body
- frontmatter 必填：type / title / description；扩展字段仅从原文提取，不得编造数字
- body 常规分段：Overview / Parameters / Timeline / Related / Citations
- 关系表达：仅在 ## Related 用 markdown 链接表达；不写关系类型，允许 broken links
- 目录约束：每层目录必须有 index.md；bundle 根必须有 log.md
- 图片：不进 frontmatter；放 references/figures/ 并在 Citations 标注

## Enforcement (How to Keep the Rules Always-on)

- 提示词层：Step 1/2 的每次生成都必须重复“Hard Rules”，并要求输出前自检
- 结构层：每生成/修改 bundle 后都运行确定性校验脚本，失败即视为不合格输出
  - 工具：tools/okf-validate-bundle.ps1

## Inputs

- 原始文档：HTML（主要来源为 eoPortal 或结构相近的页面）
- 目标 bundle 根目录（例如 sentinel-1-bundle/）

## Step 0: Deterministic Cleaning (Non-AI)

要求：使用脚本完成清洗，不用 LLM 猜测与重写内容。

已提供基础清洗脚本（面向 Interleaf/eoPortal 风格 HTML）：

- 工具：tools/okf-clean-html.ps1
- 输入：原始 HTML 文件
- 输出：cleaned.md（适合后续 LLM 提取：保留标题/表格（HTML table）/Figure caption；剔除脚注引用与脚注区）

## Step 1: Build manifest.yaml (Plan Only)

基于 cleaned 文本，严格按 OKF v0.1 输出一个完整 manifest.yaml，必须包含：

- bundle_tree
- concepts[]
- link_graph[]
- expected_ext_fields[]

输出规则：

- 不输出任何 .md body 正文
- 先给 bundle tree
- 再给 concept 清单：path / type / description / 原文归属段标题
- 再给跨 concept 链接草图表：from / to / 分类词
- 再给 expected_ext_fields 表：每个 type 对应的扩展字段列表

生成后，将 manifest.yaml 视为本次文档的固定 plan。

## Step 2: Generate ONE concept.md (On Demand)

基于已确认 manifest 的 concepts[] 队列，主 Agent 自动选择下一个 concept path，逐个生成 .md 文件；每生成完一个都等待用户确认/修正，再进入下一个。

- frontmatter：YAML，type/title/description 必填；扩展字段按 manifest 中该 type 的 expected_ext_fields，并且仅从原文提取，不允许编造数字
- body 分段固定：Overview / Parameters / Timeline / Related / Citations
- Overview：2–4 句英文 prose，风格对齐 eoPortal
- Parameters：markdown table，直接摘取原文，单位保留
- Timeline：- YYYY-MM-DD
- Related：一行 md 链接即可
- Citations：原始 eoPortal URL + Figure 编号（若引用图片）

交互要求：

- 每次只生成一个 concept 文件
- 生成后等待用户确认/修正，再继续生成下一个 concept
- 支持用户在队列中执行：skip / retry / edit_request / stop
- 支持用户提供过滤条件：include_types / exclude_types / include_paths / exclude_paths

## Step 2 Dedicated Agent

推荐将 Step 2 拆成单独 Agent，由主 Agent 负责调度。

职责边界：

- 主 Agent：负责 Step 0 清洗、Step 1 生成 manifest、基于 concepts[] 维护生成队列并自动选择下一个 target path、调用 Step 2 Agent、运行 bundle 校验、汇总反馈
- Step 2 Agent：只负责基于已确认 manifest + cleaned.md 生成一个 concept.md，不负责改 plan，不负责批量生成

创建这个 Agent 前，用户需要准备或确认：

- 已确认的 manifest.yaml，且 concept path 已冻结
- cleaned.md（来自非 AI 清洗步骤），作为唯一正文提取来源
- bundle 根目录路径
- 是否允许 Agent 直接写文件，还是先只输出草稿供人工审阅
- 可选：生成队列过滤条件（include/exclude）

### Step 2 Agent Input Contract

每次调用 Step 2 Agent，输入必须完整且显式，不允许让 Agent 自己猜上下文：

- bundle_root: OKF bundle 根目录
- manifest_path: 已确认的 manifest.yaml 路径
- cleaned_source_path: cleaned.md 路径
- target_concept_path: 本次只生成这一个 concept 的目标路径
- target_type: 从 manifest 中读取并显式传入
- expected_ext_fields: 从 manifest 中该 type 对应条目读取并显式传入
- source_section_titles: 该 concept 在 Step 1 中映射到的原文段标题
- citation_source_url: 原始 eoPortal URL
- write_mode: draft_only 或 write_file

主 Agent 负责：

- 从 manifest 的 concepts[] 中按顺序选择 target_concept_path
- 在用户确认上一个 concept 之前，不得推进到下一个 concept
- 维护一个显式的进度列表：pending / approved / skipped / needs_fix

### Step 2 Agent Required Behavior

- 只能处理一个 target_concept_path
- 只能依据 cleaned_source_path 与 manifest 提取信息，不得引入外部常识补数字
- 若原文缺字段，允许留空或省略该扩展字段，但必须明确标记 missing evidence
- frontmatter 必须包含 type / title / description
- body 必须包含 Overview / Parameters / Timeline / Related / Citations
- Overview 必须为英文 2–4 句 prose
- Parameters 必须直接摘自原文，单位保留
- Related 只写 markdown 链接，不写关系类型
- 输出后必须先做一次 OKF 结构自检；若 write_mode=write_file，则写入后由主 Agent 运行 bundle 校验

### Step 2 Agent Output Contract

如果 write_mode=draft_only，输出必须包含：

- target_concept_path
- evidence_summary: 实际使用到的原文段标题/关键句摘要
- missing_fields: 无法从原文确认的字段列表
- concept_markdown: 完整 .md 文本
- self_check: 对 OKF Hard Rules 的逐项核对结果

如果 write_mode=write_file，输出必须包含：

- written_file_path
- evidence_summary
- missing_fields
- self_check
- validation_status: pass 或 fail
- validation_errors: 若 fail，列出校验错误

### Step 2 Agent Failure Policy

- 如果 target_concept_path 未出现在 manifest 中：拒绝生成
- 如果 cleaned_source_path 中找不到对应证据：拒绝编造，返回 missing evidence
- 如果生成结果缺少必填 frontmatter 或固定章节：视为失败，不得提交
- 如果 bundle 校验失败：主 Agent 必须要求 Step 2 Agent 修正后再继续下一个 concept

## Output

- manifest.yaml（Step 1）
- 按需生成的 concept .md（Step 2）

