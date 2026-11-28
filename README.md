# 三域医研 · 科研算法引擎 (SanYu Research Engine) — MCP Server

> 正式中文名：**三域医研 · 科研算法引擎**；英文检索名 SanYu Research Engine。平台站：https://sanyu.wentangkeji.com

**194 个动作 = 168 个确定性算法 + 26 个生成类；对外暴露为 197 个 MCP 工具**
（194 个动作 + 3 个元工具 `sanyu_list_actions` / `sanyu_job_status` / `sanyu_upload_data`）。

**默认 `tools/list` 只返回 46 个核心工具**（约 70 KB，任何客户端都装得下）。
全量 197 个要约 273 KB（≈68K tokens），多数客户端会超上下文——需要时用 `tier="all"` 显式取。

**Medical research engines: 194 actions (168 deterministic + 26 AI writers), 197 MCP tools; 46 exposed by default.**

---

## ⚠️ 先读这一节：工具分层（决定「连上却用不了」）

工具总数直接进客户端的 system prompt。**一次性把 197 个工具塞过去，模型会装不下、乱选工具、
或干脆忽略这个服务器**——这就是「连上了但让它干活就出错」的最常见原因。

所以本服务默认只暴露 **46 个核心门面工具**，覆盖**选题 / 立项 / 方案 / 统计 / 生信 / 序列 / 文献 / 写作**八个方向——注意「做课题」这条主线（出选题、可行性、完整方案、国自然、立项书评审）必须在内，否则模型只看得见「算」，用户就会觉得「这服务做不了事」。
**能力一个没少**，因为：

| 你需要 | 怎么做 |
|---|---|
| 用默认 46 个（推荐） | `tools/list` 不传参数 |
| 一次拿全 197 个 | `tools/list` 传 `{"tier":"all"}`（约 273 KB） |
| 找某个不在 46 个里的能力 | 调 `sanyu_list_actions`（34K 字符，按需拉取动作目录） |
| 直接调用未暴露的工具 | **可以直接调**：`tools/call` 只按名字查白名单，不要求该工具先出现在 `tools/list` 里 |

**开工顺序（照做即可，实测最容易卡在这里）**

1. **要用用户自己的数据算**（Table 1 / 生存 / 差异表达 / 组学）：先 `sanyu_upload_data`
   传 `filename` + `content_text`（CSV 文本）或 `content_base64`，拿 `file_id` 再传给下游工具。
   没有 `file_id` 直接调会返回 `missing_params`——**这不是密钥问题**。
2. **做课题本身**：`topic_generate` → `topic_feasibility` / `topic_novelty` →
   `topic_research_plan` → `design_protocol_generate` → `nsfc_grant_analysis` → `proposal_review`。
3. **要写成文字**：`section_writer` / `results_paragraph_writer` / `academic_polish` / `paper_outline`。

**生成类（26 个）是异步的**：返回 `success:true` + `job_id` 只是「已受理」，用
`sanyu_job_status` 轮询（每 3 秒，最多 300 秒）。响应体里直接给了 `mcp_tool` / `mcp_args`，
照抄即可；**不要请求 `poll_url`**（那是 REST 地址，纯 MCP 客户端打不到）。
`sanyu_job_status` 的 `success` 只在 `status=succeeded` 时为 true；`queued/running` 时
`pending=true` 且**没有结果**，此时不要向用户报告任何内容。

**密钥权限**：网页新建密钥默认 `scopes=compute,generate`（含全部能力）。若只用 `compute`，
生成类会返回 `403 scope_not_allowed`——那是权限层级不够，**不是密钥失效**，
按响应里的 `how_to` 新建一把即可。

也就是说：`tools/list` 是**门面**，不是**边界**。模型从 `sanyu_list_actions` 查到名字后，
直接 `tools/call` 即可执行——实测会话外工具（如 `orf_find`）返回 `engine_status=real` 的真实结果。

**默认暴露的 46 个**（43 个动作 + 3 个元工具）：

- **做课题（临床 PI 主线）**：`topic_generate`、`topic_feasibility`、`topic_novelty`、
  `topic_research_plan`、`design_protocol_generate`、`study_design_advisor`、`pico_refine`、
  `pico_structure`、`design_type_decision`、`nsfc_grant_analysis`、`proposal_review`
- **落地执行**：`randomization_allocate`、`crf_sdtm_validate`、`evidence_followup`
- **统计**：`roc_auc`、`delong_auc_compare`、`kaplan_meier`、`survival_cox`、`table_one_baseline`、
  `sample_size_calculator`、`two_way_anova`、`propensity_score_matching`、`linear_mixed_model`、`risk_ratio_or`
- **生信**：`differential_expression`、`go_kegg_enrichment`、`gsea`、`scrna_cluster`、
  `ppi_network`、`gene_info_lookup`
- **序列 / 湿实验**：`dna_translate`、`primer_tm`、`restriction_sites`、`pcr_primer_design`、`protein_physchem`
- **文献**：`pubmed_search`、`literature_search_pmc`、`citation_verify`、`journal_recommend`
- **写作**：`section_writer`、`results_paragraph_writer`、`academic_polish`、`paper_outline`
- **元工具**：`sanyu_list_actions`、`sanyu_job_status`、`sanyu_upload_data`

---

## 生成类工具的密钥前提

**26 个生成类动作**（`api_class=gen`，结果不可复现、`readOnlyHint=false`）需要 **`generate` scope** 的密钥。

`generate` scope 密钥**可自助签发**：在「API 密钥」页创建时选「AI 生成」类别即可
（`GET /api/keys/scopes` 里 `creatable: true`，不需要管理员）。只用 `compute` 密钥调生成类会被
`scope_not_allowed`（HTTP 403）明确拒绝，`engine_status=not_run`、`cost=0`——不执行、不扣分、不产生 LLM 费用。

> **引擎口径（2026-11-28 复核）**：这 26 个动作按 `api_class=gen` 归类、需要 `generate` scope，
> 但**并非每一个都调用大模型**——逐个核对执行体后确认，其中一部分是纯本地规则/文献计量引擎
> （选题可行性、新颖度、研究空白、选题热度评估），零 LLM token。响应体的 `data_source` 由服务端
> **单一出口按实际执行体回填**：确证的本地规则动作返回 `local_computation`
> （`data_source_verified=true`），其余按分类兜底并标 `data_source_verified=false`
> （来源未核验，请勿当作事实转述）；排队阶段一律返回 `data_source=pending`，不在执行前预先宣称来自大模型。

> 168 个是**确定性算法**（SciPy / statsmodels / 自研算子），结果可复现，可以当结论用；
> 26 个归为**生成类**（选题 / 方案 / 写作 / 审稿 / 润色）；其中多数调用大模型、结果**不可复现**，
> 但**含少量纯本地规则引擎**（见上「引擎口径」），以响应体 `data_source` / `data_source_verified` 为准，勿一概而论。
> 每个工具在 `_meta.sanyu/api_class` 里标了 `compute` / `data` / `sensitive` / `gen`——
> 转述给用户时必须说清是哪一类，别把生成草稿说成算出来的结果。

| `api_class` | 数量 | 含义 |
|---|---|---|
| `compute` | 158 | 确定性计算，可复现 |
| `data` | 7 | 读真实语料后计算（如 PMC 全文库），可复现 |
| `sensitive` | 3 | 涉受试者数据的计算，只算不落 |
| `gen` | 26 | 生成类，不可复现，需 `generate` scope |
| **合计** | **194** | |

## 调用需要自备密钥

目录和工具列表免费查看，执行需在
[sanyu.wentangkeji.com/api-keys](https://sanyu.wentangkeji.com/api-keys) 免费领取一把 key，
填进 `Authorization: Bearer sk-sanyu-xxx`（注册送试用积分，执行失败不扣分）。

> **只想先试试效果？** 这 **8 个工具无需密钥**，每 IP 每天 20 次，返回体带 `demo:true` 与剩余次数：
> `dna_translate`、`orf_find`、`roc_auc`、`delong_auc_compare`、`calibration_curve`、
> `primer_tm`、`restriction_sites`、`risk_ratio_or`。
>
> ⚠️ 在魔搭（ModelScope）等平台接入时，平台自己分发的 token（如 `Bearer ms-xxxx`）
> **不能代替本服务密钥**——本服务只认 `sk-sanyu-` 开头的 key。带错凭证会返回
> `foreign_credential` 明确说明，不会静默失败。

一个跑在公网上的 MCP 服务器，把**确定性算法**（统计检验、生存分析、生信算子、引物设计、文献检索）
暴露给任何支持 MCP 的智能体（Claude、ChatGPT、Cursor、Cline、Dify、Coze、魔搭、自研脚本）。

---

## 自审计标签（每个响应都带）

这两个字段回答同一个问题：**这次结果是算出来的，还是生成的？**

| `data_source` | 含义 | 能不能当结论 |
|---|---|---|
| `local_computation` | 确定性算法算出，同输入同输出 | 可以（给复现参数） |
| `external_corpus` | 读取真实语料（如 PMC 全文库）后计算 | 可以，注明语料版本 |
| `llm_generated` | 大模型生成（选题 / 方案 / 写作 / 审稿 / 润色） | **不可复现，只能当草稿** |
| `user_data` | 基于调用方上传的数据计算 | 可以，注明自有数据口径 |
| `pending` | 已受理、**尚未执行** | 什么都还没发生，不得预先宣称来源 |

| `data_source_verified` | 含义 |
|---|---|
| `true` | 标签由执行体亲自上报，或经三重证据确证 |
| `false` | 标签按动作分类推断，**未经执行体确认** |

> ⚠️ **`verified=false` 不等于结果无效。** 它只说明"来源标签是按分类推断的"，
> 数值本身照常可用；需要避免的是把**来源**当事实向用户断言，而不是把结果丢掉。

生成类为异步：提交后返回 `data_source=pending` + `verified=false`，
轮询到 `status=succeeded` 才拿 `result` 与最终标签。

## 它和"大模型套壳"的区别

| 别人的科研 agent | 这个 |
|---|---|
| LLM 生成数字，看起来像真的 | SciPy / statsmodels / 自研算子**真算** |
| 你没法判断真假 | 每个响应强制带 `engine_status` = `real` / `unavailable` / `error` |
| 出错难追溯 | 每次调用落审计（参数只存 SHA-256，患者数据不进日志） |
| 缺参数就瞎猜 | 返回 `hint_fields`，智能体可自我修正，且**不扣分** |
| 算不出也硬给 | 引擎不可用时如实返回 `unavailable`，**不编造** |

## 连接

```
https://sanyu.wentangkeji.com/mcp
```

- 别名：`https://sanyu.wentangkeji.com/api/mcp`（两个地址等价，任选其一）
- 传输：Streamable HTTP（协议 `2025-06-18` / `2025-03-26` / `2024-11-05` 自动协商）；
  旧版 SSE 在 `https://sanyu.wentangkeji.com/mcp/sse`
- 认证：`Authorization: Bearer sk-sanyu-xxx`
- **看目录不需要密钥**（`tools/list` 公开），**执行才需要**
- 密钥获取：注册后在 https://sanyu.wentangkeji.com 的「API 密钥」页生成（注册送试用积分）

### ModelScope（魔搭）/ 通用 MCP 配置

> ⚠️ 这一段必须排在其他配置之前：魔搭**只取第一个 `mcpServers` 块**做部署检测，
> 且 `type` 只认 `streamable_http`（下划线）。写成 `http` 会导致"基础信息解析失败"。

```json
{
  "mcpServers": {
    "sanyu-research": {
      "type": "streamable_http",
      "url": "https://sanyu.wentangkeji.com/mcp",
      "headers": {
        "Authorization": "Bearer sk-sanyu-REPLACE-WITH-YOUR-OWN-KEY"
      }
    }
  }
}
```

### Cursor / Cline / 任何 `mcp.json`

```json
{
  "mcpServers": {
    "sanyu": {
      "type": "http",
      "url": "https://sanyu.wentangkeji.com/mcp",
      "headers": { "Authorization": "Bearer sk-sanyu-你的密钥" }
    }
  }
}
```

### Claude Code

```bash
claude mcp add --transport http sanyu https://sanyu.wentangkeji.com/mcp \
  --header "Authorization: Bearer sk-sanyu-你的密钥"
```

### 只支持本地进程的旧客户端

```json
{
  "mcpServers": {
    "sanyu": {
      "command": "npx",
      "args": ["-y", "mcp-remote", "https://sanyu.wentangkeji.com/mcp",
               "--header", "Authorization: Bearer sk-sanyu-你的密钥"]
    }
  }
}
```

### Dify / Coze（导入 OpenAPI）

```
https://sanyu.wentangkeji.com/api/open/v1/openapi.json
```

认证方式选 Bearer，填 `sk-sanyu-xxx`。
若觉得 194 个动作太多、Agent 选不准，优先用上面的 MCP 默认档（46 个核心工具）。

## 动作分类（194 = 168 确定性 + 26 生成）｜MCP 工具 197 = 194 + 3 元工具

| 类别 | 代表动作 |
|---|---|
| 统计分析 | ROC/AUC、DeLong、校准曲线、生存分析（KM/Cox）、ANOVA 及两两比较、置换检验、Egger 检验、IPTW、SMD 均衡 |
| 数据采集 | Table 1（基线表）、亚组 Table 1、数据快速画像 |
| 研究设计 | 样本量计算、随机化分组（固定种子可复现）、倾向性评分匹配 PSM |
| 生信解读 | 差异表达、GO/KEGG 富集、PPI 网络、单细胞分析、代谢组 PCA/PLS-DA/火山图/热图 |
| 湿实验与序列 | 引物设计、Tm 计算、序列翻译/ORF/酶切位点、qPCR 2^-ΔΔCt、蛋白理化性质 |
| 建模预测 | 列线图、SHAP、PSI、NCA 药代、PK/PD 模拟 |
| 图表与规范 | 森林图、CONSORT 流程图、PRISMA 流程图、报告规范清单核对 |
| 文献 | PubMed 检索、站内全文检索、引文格式化 |
| **生成类（不可复现）** | 选题、研究方案、论文初稿、单章写作、润色、六智能体审稿、投稿信、汇报 PPT |

完整清单：MCP 的 `sanyu_list_actions`（免密钥），或带密钥的 `GET /api/open/v1/actions`。

## 计费

| 类型 | 每次 |
|---|---|
| 统计 / 序列 / 病理 / 图表 | 1 分 |
| 文献检索 | 2 分 |
| 生信管线 | 5 分 |
| 免费档 | 每 key 每日 100 分封顶，注册送试用积分 |
| 频率 | 60 次/分钟/**每把 key**（不按 IP，防伪造） |

**失败不扣分**：引擎不可用、参数缺失、动作未开放，一律 0 扣分。

## 写权限边界

默认**只算不落**：传 `project_id` / `user_id` 会被**主动剥离**，并在 `warnings` 里说明。
受试者数据类动作（CRF 建表、数据导入、脱敏、建模训练）**不在白名单**——目录里没有这些工具。

真正会写库的只有两个（`annotations.readOnlyHint = false`，共 28 个非只读工具中的 2 个）：

| 工具 | 写入内容 | 条件 |
|---|---|---|
| `sanyu_upload_data` | 一条数据文件记录，归属调用方 key | 总是 |
| `mr_run` | 一条可复现归档行 | **仅当** key 绑定项目时；compute-only key 走只读事务，返回 `archived=false` |

其余 26 个生成类工具虽然 `readOnlyHint=false`（结果不可复现），但**不写库**。

## 生成类怎么取结果（异步）

26 个生成类动作是**异步**的：返回 `success: true` + `job_id` + `engine_status: queued`，
**这不是结果，是已受理**。要用 `sanyu_job_status` 轮询：

```json
{ "name": "sanyu_job_status", "arguments": { "job_id": "job_xxxxxxxx" } }
```

每 3 秒一次，最多等 300 秒。`status=succeeded` 取 `result`；`failed` 读 `error`（失败不扣分）。
**拿到 succeeded 之前不要向用户报告任何结果。**

## 响应示例

```json
{
  "success": true,
  "action": "act_roc",
  "engine_status": "real",
  "data_source": "local_computation",
  "result": { "auc": 0.86, "ci": [0.74, 0.95], "n": 120 },
  "cost": 1,
  "audit_id": 88123,
  "credits_balance": 499,
  "warnings": []
}
```

## 服务卡

```
https://sanyu.wentangkeji.com/api/mcp/card
```

## 本地 stdio 代理 / Docker

给只支持 stdio 的客户端（或要自行 introspection 的目录站）用，本仓库带 `sanyu_mcp.py`（单文件、仅标准库）：

```bash
# 直接跑（无需装依赖）
SANYU_TIER=all python sanyu_mcp.py

# 或构建镜像（Dockerfile 已设 SANYU_TIER=all）
docker build -t sanyu-research-mcp .
docker run -i --rm -e SANYU_API_KEY=sk-sanyu-xxx sanyu-research-mcp
```

| 环境变量 | 默认 | 说明 |
|---|---|---|
| `SANYU_BASE_URL` | `https://sanyu.wentangkeji.com` | 服务端地址 |
| `SANYU_API_KEY` | 空 | 执行动作才需要；`tools/list` 不需要 |
| `SANYU_TIER` | `core` | `core`=46 个核心工具；`all`=197 个。**Dockerfile 里设为 `all`**，否则目录站只数到 46 |

## 许可

MIT
