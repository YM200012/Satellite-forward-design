# Satellite Forward Design — OKF Packager

本仓库当前发布的是卫星正向设计项目中的 `okf-packager` Skill。它把卫星/航天任务 HTML 长文档整理为 OKF v0.1 知识库 bundle，并用“确定性清洗 → manifest 规划 → 单 concept 写作 → bundle 校验”的方式控制事实来源和输出质量。

> 当前版本完整保留已安装 Skill、两个 Agent prompt 和 macOS 工具的内容；同时提供一份可直接安装的 Windows PowerShell 版本。没有改写原 Skill 或 Agent 规则。

## 核心能力

- 在 AI 提取前执行非 AI 清洗，减少导航、页脚、脚注等噪声。
- 先生成 `manifest.yaml`，冻结目录、concept 清单、链接草图和扩展字段规划。
- 主 Agent 在 Step 2 逐个调用 `okf-concept-writer`，每次只生成一个 concept 文件。
- concept 只允许使用 `cleaned.md` 和 manifest 中的证据，不允许从外部资料补数字。
- 用确定性脚本检查 `log.md`、目录 `index.md`、YAML frontmatter 及必填字段。
- 网页下载完成后，清洗、规划、写作与校验均可在离线环境中进行。

## 双 Agent 架构

| 组件 | 职责 | 不负责的内容 |
|---|---|---|
| 主 Agent | 运行清洗、生成 manifest、维护 concept 队列、调用写作 Agent、执行校验与汇总 | 不一次性直接撰写全部 concept 正文 |
| `okf-concept-writer` | 根据明确 target 和本地证据，一次生成一个完整 `concept.md` | 不修改 manifest、不做跨 concept 规划、不联网补充资料 |

主 Agent 与第二 Agent 的原始 prompt 分别位于：

- [`agents/main-agent/prompt.md`](agents/main-agent/prompt.md)
- [`agents/okf-concept-writer/prompt.md`](agents/okf-concept-writer/prompt.md)

## 仓库结构

```text
.
├── README.md
├── SKILL.md
├── agents/
│   ├── openai.yaml
│   ├── main-agent/prompt.md
│   └── okf-concept-writer/prompt.md
├── tools/
│   ├── okf-clean-html.ps1
│   └── okf-validate-bundle.ps1
└── platforms/
    └── windows/
        └── okf-packager/
            ├── SKILL.md
            ├── agents/...
            └── tools/
                ├── okf-clean-html.ps1
                └── okf-validate-bundle.ps1
```

根目录是一份完整的当前 macOS Skill。为保持原 Skill 中的工具路径不变，macOS 工具沿用 `.ps1` 文件名，但内部是可直接执行的 Python 3 脚本。`platforms/windows/okf-packager/` 是独立完整的 Windows 包，其中两个工具均为原生 PowerShell 脚本。

## 安装到 Codex

### macOS

需要 Python 3。克隆仓库后，把仓库根目录复制到 Codex 的 Skills 目录：

```bash
git clone https://github.com/YM200012/Satellite-forward-design.git
cp -R Satellite-forward-design "$HOME/.codex/skills/okf-packager"
chmod +x "$HOME/.codex/skills/okf-packager/tools/"*.ps1
```

如果目标目录中已有旧版，请先备份或移走旧目录，避免新旧文件混合。

### Windows

Windows 版本依赖 Windows PowerShell 5.1 或 PowerShell 7，并使用 Windows 自带的 `HTMLFile` COM 组件执行 HTML 解析。将完整 Windows 包复制到 Codex Skills 目录：

```powershell
git clone https://github.com/YM200012/Satellite-forward-design.git
Copy-Item -Recurse `
  .\Satellite-forward-design\platforms\windows\okf-packager `
  "$env:USERPROFILE\.codex\skills\okf-packager"
```

## 使用方法

在 Codex 中明确调用：

```text
使用 $okf-packager，把本地卫星任务 HTML 整理为 OKF v0.1 bundle。
原始网页只用于下载 HTML；完成下载后禁止联网检索补充资料。
write_mode=write_file。
```

建议显式提供：

- 原始 HTML 文件路径；
- bundle 输出根目录；
- 原始网页 URL，用于 Citations；
- `write_mode`：`draft_only` 或 `write_file`；
- 可选的 concept 类型或路径过滤条件。

## 脚本单独运行

### macOS：清洗 HTML

根目录的工具虽然扩展名为 `.ps1`，但应直接执行，或交给 Python 3；不要交给 PowerShell。

```bash
./tools/okf-clean-html.ps1 \
  -InputHtmlPath source.html \
  -OutputPath cleaned.md
```

### macOS：校验 bundle

```bash
./tools/okf-validate-bundle.ps1 \
  -BundleRoot ./sentinel-1-bundle
```

### Windows：清洗 HTML

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\tools\okf-clean-html.ps1 `
  -InputHtmlPath .\source.html `
  -OutputPath .\cleaned.md
```

### Windows：校验 bundle

```powershell
powershell -NoProfile -ExecutionPolicy Bypass `
  -File .\tools\okf-validate-bundle.ps1 `
  -BundleRoot .\sentinel-1-bundle
```

上述 Windows 命令应在 `platforms/windows/okf-packager/` 内执行。

## OKF 输出约束

每个 concept 文件必须包含 YAML frontmatter 和 Markdown body。frontmatter 至少包括：

- `type`
- `title`
- `description`

正文按 Skill 规则组织为 `Overview`、`Parameters`、`Timeline`、`Related`、`Citations`。扩展字段、参数、日期和引用只允许从清洗后的本地来源提取；缺少证据时应省略或报告 `missing evidence`，不能编造。

典型输出结构：

```text
bundle-root/
├── manifest.yaml
├── index.md
├── log.md
├── satellites/
│   ├── index.md
│   └── example-satellite.md
└── references/
    └── figures/
```

## 已知限制

1. 当前清洗器只处理 HTML `<body>` 的直属 `<p>` 和 `<table>` 节点，适合旧式 Interleaf/eoPortal 页面。正文嵌套在多层容器中的现代网页可能得到空结果；遇到这种情况应停止 Step 1，不能让 Agent 根据空输入继续生成。
2. 当前 validator 只检查根 `log.md`、各子目录 `index.md`、frontmatter 以及 `type/title/description`。它不检查五个正文分段、引用真实性、时间格式或链接可达性。
3. Windows 清洗器依赖 `HTMLFile` COM，因此应在 Windows 环境运行；macOS/Linux 请使用仓库根目录的 Python 版本。
4. Skill 中的默认交互方式是逐个 concept 生成并确认。若需要自动完成全部 concept，必须在任务中明确授权，并仍保持“一次调用只写一个 target”和“每项后校验”的约束。

## 版本边界

- OKF 规范版本：v0.1
- 当前发布内容：`okf-packager` Skill、两个 Agent、macOS 工具、Windows PowerShell 完整包
- 本仓库未包含网页抓取结果、卫星数据库或具体任务生成的 OKF bundle

