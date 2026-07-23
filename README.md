# Claude Code StatusLine 配置说明

为 Claude Code 配置 4 行状态栏，显示 12 项独立颜色的会话状态指标。

## 最终效果

```
🤖 Model deepseek-v4-pro[1m]  📁 C:/Users/A/project    🌿 Git main +2 ~1
⚙️ Skills 48  🪝 Hooks 2  💰 Cost $1.23  ⏳ Elap 15m  🕐 Time 14:30
📥 TokIn 250kt  📤 TokOut 1500  💾 Cache 30%
📊 ctx 65%  ██████░░░░
📡 Streaming ▰▰▰▰▰▱▱▱▱▱▱▱▱▱ 5 blk
```
<img width="780" height="111" alt="image" src="https://github.com/user-attachments/assets/9a38c734-080a-4d88-bfe0-130c02ddcdaa" />

> 第 5 行是**实时生成进度**：助手回复期间随 `MessageDisplay` 批次增长，回复完成后回到 `✅ Ready`。详见下文「实时进度指示」。

## 4 行布局

| 行 | 内容 | 说明 |
|----|------|------|
| **Line 1** | Model · Path · Git | 模型名+窗口大小、完整路径、Git 分支+改动计数 |
| **Line 2** | Skills · Hooks · Cost · Elap · Time | 技能数、钩子数、累计花费、对话时长、当前时间 |
| **Line 3** | TokIn · TokOut · Cache | 输入 token、输出 token、缓存命中率 |
| **Line 4** | ctx 进度条 | 上下文窗口使用率（10 格 + 百分比） |
| **Line 5** | Progress 实时进度 | 助手生成阶段：Thinking / Streaming（▰▱ 随批次增长）/ Ready |

## 12 项指标与颜色

| 图标 | 标题 | 字段来源 | 颜色 | ANSI |
|------|------|----------|------|------|
| 🤖 | Model | `model.display_name` + `context_window.context_window_size` | 亮青 | `[96m` |
| 📁 | Path | `workspace.current_dir` | 亮白 | `[97m` |
| 🌿 | Git | `git branch --show-current` + diff 计数 | 亮绿 | `[92m` |
| ⚙️ | Skills | `~/.claude/skills/` 目录数 | 亮洋红 | `[95m` |
| 🪝 | Hooks | `settings.json` hooks 配置条目数 | 亮蓝 | `[94m` |
| 💰 | Cost | `cost.total_cost_usd` | 亮黄 | `[93m` |
| ⏳ | Elap | `cost.total_duration_ms` | 亮红 | `[91m` |
| 🕐 | Time | 系统当前时间 `HH:mm` | 灰 | `[90m` |
| 📥 | TokIn | `context_window.total_input_tokens` | 青 | `[36m` |
| 📤 | TokOut | `context_window.total_output_tokens` | 洋红 | `[35m` |
| 💾 | Cache | `current_usage.cache_read / (input + cache_create + cache_read)` | 绿 | `[32m` |
| 📊 | ctx | `context_window.used_percentage` + 10格进度条 | 白 | `[37m` |

### 上下文进度条颜色

| 使用率 | 颜色 | 含义 |
|--------|------|------|
| < 70% | 🟢 绿 | 正常 |
| 70% – 89% | 🟡 黄 | 预警 |
| ≥ 90% | 🔴 红 | 建议 `/compact` |

### 文字样式

- **图标**：正体（normal）—— 保证 emoji 渲染清晰
- **标题**：斜体 `[XX;3m`
- **数据**：斜体 `[XX;3m`

## 📡 实时进度指示（Line 5）

第 5 行显示助手**当前回复的生成阶段**，在回复进行中实时动画：

| 阶段 | 触发 | 显示 | 颜色 |
|------|------|------|------|
| Thinking | `UserPromptSubmit`（你发送消息后） | `💭 ⠹ Thinking ▱▱▱…`（旋转 spinner） | 蓝 |
| Streaming | `MessageDisplay`（流式输出每个批次） | `📡 Streaming ▰▰▰▰▰▱▱… N blk`（随批次增长） | 青 |
| Ready | `Stop` / `StopFailure`（回复完成） | `✅ Ready ▱▱▱…` | 灰 |

### 工作原理

Claude Code 的 statusLine JSON **不包含**"回复完成百分比"字段，且默认只在消息边界刷新。本功能通过 **hook 写状态文件 + `refreshInterval` 轮询**实现真实流式反馈：

1. `progress-hook.py` 由 hook 调用，按 `session_id` 写入 `~/.claude/.progress-state.json`（阶段、批次计数、时间戳）。
2. `settings.json` 中 `statusLine.refreshInterval: 1` 让状态栏每秒重渲染，读取该文件。

### 启用步骤

1. 复制 `progress-hook.py` 到 `~/.claude/progress-hook.py`
2. 在 `~/.claude/settings.json` 的 `statusLine` 块加 `"refreshInterval": 1`，并添加 hooks（见 `settings-statusline-example.json`）：

```json
"statusLine": { "type": "command", "command": "python3 ~/.claude/statusline.sh", "padding": 2, "refreshInterval": 1 },
"hooks": {
  "UserPromptSubmit": [{ "matcher": "", "hooks": [{ "type": "command", "command": "python3 ~/.claude/progress-hook.py thinking" }] }],
  "MessageDisplay":   [{ "matcher": "", "hooks": [{ "type": "command", "command": "python3 ~/.claude/progress-hook.py streaming" }] }],
  "Stop":             [{ "matcher": "", "hooks": [{ "type": "command", "command": "python3 ~/.claude/progress-hook.py idle" }] }],
  "StopFailure":      [{ "matcher": "", "hooks": [{ "type": "command", "command": "python3 ~/.claude/progress-hook.py idle" }] }]
}
```

### 局限

- 进度条按**批次计数**增长（每收到一批输出 +1 格，封顶宽度），**无法显示真实百分比**——模型不预告知总长度，故无 0–100% 的确定值。
- 动画依赖 `refreshInterval`，粒度约 1 秒；纯思考阶段（首 token 前）若终端不刷新则 spinner 暂停。

## ✨ 动态流光效果（v3.0 新增）

所有数值类指标使用 **ANSI 24-bit True Color 渐变**渲染，每个字符独立着色，形成金属光泽般的色彩过渡。每次脚本执行色相偏移 17°，约 21 次刷新完成一个色相循环，产生"流动"的视觉效果。

### 流光覆盖范围

| 指标 | 数值示例 | 渐变色系 |
|------|---------|----------|
| Skills | `48` | 洋红→紫 |
| Hooks | `0` | 蓝→青 |
| Cost | `$0.68` | 金→橙 |
| Elap | `8m` | 红→橙 |
| Time | `23:13` | 暖灰→金 |
| TokIn | `47.5kt` | 青→绿 |
| TokOut | `778` | 粉→洋红 |
| Cache | `99%` | 绿→黄 |
| ctx % | `24%` | 红→黄（随进度条） |
| ctx bar | `████░░░░` | 青→红的液态金属渐变 |

Model 名称、Git 分支、路径文本保持不变（仅数值流光）。

### 色相轮转

- 状态文件：`~/.claude/glow-state.txt`（自动创建，存储递增计数器）
- 每次调用步长：17°（约 21 次刷新完成一个完整色相循环）
- 每个指标保持独立的色彩身份（base hue），流光仅在其基础色上微微偏移

### 终端兼容

- **Windows Terminal** / **iTerm2** / **Konsole** / **GNOME Terminal**：完整 True Color 渐变
- **不支持 True Color 的终端**：自动回退到现有 4-bit 颜色方案（无渐变但功能正常）

## 文件清单

本目录包含以下文件：

```
statusline/
├── statusline.sh                     # Python3 跨平台版本（推荐）
├── statusline.ps1                    # PowerShell Windows 原生版本
├── progress-hook.py                  # 实时进度 hook 处理器（配合 Line 5）
├── settings-statusline-example.json  # 配置参考
├── README.md                         # 本说明文档
├── statusline-3line.sh               # 旧版：3行 bash+jq 版本
├── statusline-3line.ps1              # 旧版：3行 PowerShell 版本
├── STATUSLINE_3LINE_README.md        # 旧版说明
├── statusLine配置.txt                # 参考文章原文
├── stats-cache.json                  # 旧缓存数据
└── usage-log.txt                     # 使用日志
```

## 安装与配置

### 方法一：Python 版（Windows / macOS / Linux）

**前提：** Python 3.x 已安装。

1. 将脚本复制到 Claude Code 配置目录：

```bash
cp statusline.sh ~/.claude/statusline.sh
chmod +x ~/.claude/statusline.sh
```

2. 编辑 `~/.claude/settings.json`，添加 `statusLine` 配置：

```json
{
  "statusLine": {
    "type": "command",
    "command": "python3 ~/.claude/statusline.sh",
    "padding": 2
  }
}
```

> **注意：** 如果 `settings.json` 中 `"disableAllHooks": true`，status line 不会运行。确保该项为 `false` 或未设置。

### 方法二：PowerShell 版（仅 Windows）

1. 将脚本复制到 Claude Code 配置目录：

```powershell
Copy-Item statusline.ps1 ~/.claude/statusline.ps1
```

2. 编辑 `~/.claude/settings.json`：

```json
{
  "statusLine": {
    "type": "command",
    "command": "powershell -ExecutionPolicy Bypass -File ~/.claude/statusline.ps1",
    "padding": 2
  }
}
```

### 配置项说明

| 字段 | 类型 | 说明 |
|------|------|------|
| `statusLine.type` | string | 固定为 `"command"` |
| `statusLine.command` | string | 脚本执行命令 |
| `statusLine.padding` | number | 状态栏左右空格数（推荐 2） |

## 工作原理

### 数据流

```
Claude Code（每次回复后）
    │
    ├─ 收集会话状态 → 构建 JSON
    │
    ├─ stdin → 状态栏脚本
    │
    ├─ 脚本解析 JSON + 查询本地信息（git, skills, hooks）
    │
    └─ stdout → 终端底部状态栏
```

### stdin JSON 结构

脚本通过 stdin 接收当前会话的完整状态 JSON。关键字段：

```json
{
  "model": {
    "display_name": "deepseek-v4-pro"
  },
  "workspace": {
    "current_dir": "C:/Users/A/project"
  },
  "context_window": {
    "context_window_size": 1000000,
    "used_percentage": 65,
    "total_input_tokens": 250000,
    "total_output_tokens": 1500,
    "current_usage": {
      "input_tokens": 100000,
      "output_tokens": 500,
      "cache_creation_input_tokens": 5000,
      "cache_read_input_tokens": 2000
    }
  },
  "cost": {
    "total_cost_usd": 1.23,
    "total_duration_ms": 900000
  }
}
```

> **注意：** 第一次 API 调用前，`cost` 和 `context_window` 中的许多字段为 `null`。脚本已对所有字段做空值兜底处理。

### Git 缓存

Git 查询结果缓存 5 秒（固定文件名 `git-cache.txt`），避免每次脚本调用都执行多次 git 命令。

### Skills 与 Hooks 计数

- **Skills**：统计 `~/.claude/skills/` 和 `~/.claude/skills-custom/` 下的技能目录/文件数量
- **Hooks**：统计 `~/.claude/settings.json` 中 hooks 配置的条目总数

## 测试

在配置到 settings.json 之前，可手动管道测试：

### Python 版

```bash
echo '{"model":{"display_name":"Sonnet"},"workspace":{"current_dir":"/home/user/project"},"context_window":{"context_window_size":1000000,"used_percentage":65,"total_input_tokens":250000,"total_output_tokens":1500},"cost":{"total_cost_usd":1.23,"total_duration_ms":900000}}' | python3 ~/.claude/statusline.sh
```

### PowerShell 版

```powershell
$json = '{"model":{"display_name":"Sonnet"},"workspace":{"current_dir":"C:/Users/A/project"},"context_window":{"context_window_size":1000000,"used_percentage":65,"total_input_tokens":250000,"total_output_tokens":1500},"cost":{"total_cost_usd":1.23,"total_duration_ms":900000}}'
$json | powershell -ExecutionPolicy Bypass -File ~/.claude/statusline.ps1
```

## 常见问题

### 状态栏什么都不显示？

1. 确认脚本有执行权限：`ls -l ~/.claude/statusline.sh`
2. 确认 `settings.json` 中 `disableAllHooks` 不为 `true`
3. 手动运行脚本测试：`echo '{}' | python3 ~/.claude/statusline.sh`

### 显示乱码或编码错误？

- Windows Python 版已强制 stdin/stdout 为 UTF-8
- PowerShell 版已设置 `[Console]::OutputEncoding = UTF8`
- 建议使用 Windows Terminal（原生支持 UTF-8 和 emoji）

### 进度条方块显示异常？

终端不支持 Unicode 字符 `█` 和 `░`。可改为 ASCII 替代：
- 将脚本中的 `$([char]0x2588)` 改为 `#`
- 将 `$([char]0x2591)` 改为 `-`

### Git 信息不显示？

确认当前工作目录在 git 仓库内（`git status` 可正常执行）。

### 值显示为空或 0？

等待第一条 API 响应返回——在此之前 JSON 字段多为 null，脚本用默认值兜底不会报错。

## 版本历史

| 版本 | 日期 | 变更 |
|------|------|------|
| v3.1 | 2026-07-23 | 实时生成进度（Line 5）：hook + refreshInterval 驱动的 Thinking/Streaming/Ready 指示，`progress-hook.py` |
| v3.0 | 2026-06-04 | 动态流光效果：ANSI True Color 渐变 + 色相轮转（~/.claude/glow-state.txt） |
| v2.0 | 2026-06-04 | 4 行布局、12 项独立颜色、ctx 进度条、Skills/Hooks 计数 |
| v1.0 | 2026-05 | 初始 3 行 bash+jq 版本 |

## 参考

- [Claude Code StatusLine 官方文档](https://code.claude.com/docs/en/statusline)
- 参考文章：*给 Claude Code 的状态栏整整容* — NTLx (2026-04-23)
