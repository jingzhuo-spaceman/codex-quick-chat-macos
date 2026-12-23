# Codex Quick Chat for macOS

一个原生 macOS 菜单栏快速对话工具。点击菜单栏的 Codex 图标即可打开一个临时对话窗口，适合快速搜索、解释概念和头脑风暴。

它调用本机已经登录的 Codex CLI，不修改当前项目文件。

## 功能

- macOS 菜单栏常驻入口，不占用 Dock
- 半透明 macOS Material / Liquid Glass 风格界面
- 使用 `gpt-6.2-sol` 和中等推理强度
- 开启 Codex 联网搜索
- 只读沙箱，工作目录为 `/tmp`
- Markdown 渲染，支持粗体、代码、标题和列表
- 自动整理中英文混排和常见段落
- 支持中断当前请求，并重新执行上一次问题
- 临时会话，不写入项目和 Codex session 历史
- 可配置为 macOS 登录后自动启动

## 环境要求

- macOS 14 或更高版本
- Xcode Command Line Tools
- 已安装并登录 Codex CLI

确认 CLI 可用：

```bash
codex --version
codex login
```

## 构建和运行

```bash
git clone https://github.com/jingzhuo-spaceman/codex-quick-chat-macos.git
cd codex-quick-chat-macos
./scripts/build-app.sh
open CodexQuickChat.app
```

也可以直接运行 Swift Package：

```bash
swift run
```

## 接入自己的 Codex CLI

应用会按以下顺序寻找 CLI：

1. `CODEX_CLI_PATH` 环境变量
2. `~/.local/bin/codex`
3. `/opt/homebrew/bin/codex`
4. `/usr/local/bin/codex`
5. `/usr/bin/codex`

如果你的 CLI 在自定义位置，可以设置环境变量后启动应用：

```bash
export CODEX_CLI_PATH="$HOME/bin/codex"
open CodexQuickChat.app
```

如果使用其他兼容 Codex 参数的 CLI，也可以把它放在上述路径，或通过 `CODEX_CLI_PATH` 指定。

模型和推理强度在 `Sources/CodexQuickChat/main.swift` 的 `process.arguments` 中配置：

```swift
"-m", "gpt-6.2-sol",
"-c", "model_reasoning_effort=\"medium\"",
```

## 使用方式

1. 启动应用
2. 点击 macOS 菜单栏中的 Codex 图标
3. 输入问题并按回车或点击发送
4. 点击橙色停止按钮可以中断请求
5. 中断后点击继续按钮会重新执行上一次问题
6. 右上角退出图标可以退出应用

## 自动启动

可以使用 `LaunchAgent` 配置登录自动启动。示例文件：

```text
~/Library/LaunchAgents/local.codex.quickchat.plist
```

应用退出后不会被强制重新拉起。下次登录 macOS 时会再次启动。

## 隐私和数据

应用使用 `--ephemeral`，每次请求都是临时 Codex 会话。对话内容只保存在当前应用内存中，关闭应用后消失。

Codex CLI 自身的配置和登录信息仍由 Codex 管理，通常位于：

```text
~/.codex
```

## 当前限制

`codex exec --json` 当前主要在 `item.completed` 事件中返回完整回答，没有公开逐 token 增量事件。因此应用会显示执行阶段状态，并在完整回答返回后逐段呈现。

## License

MIT
