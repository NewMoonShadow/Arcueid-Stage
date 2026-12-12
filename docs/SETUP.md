# 部署与启动

当前提供源码部署方式，尚未提供经过干净电脑验收的 Windows 一键安装包。需要 Windows、Python 3.11、Godot 4.7.2，以及另行准备的游戏资源。

```powershell
git clone https://github.com/NewMoonShadow/Arcueid-Stage.git
cd Arcueid-Stage
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/setup/setup.ps1
```

环境安装到被忽略的 `runtime/python/`。若 Python 未被找到，先将 `ARCUEID_PYTHON` 指向已安装的 Python 3.11。安装脚本联网安装 Core／Proxy 轻量依赖，不下载媒体、语料、权重或底模。

恢复 [外部资源](ASSETS.md) 后，在同一 PowerShell 中设置 Godot 路径并启动：

```powershell
$env:GODOT_PATH = 'C:\Tools\Godot\Godot_v4.7.2-stable_win64.exe'
.\Start.bat -SkipVoice
```

`Start.bat -CheckOnly` 只检查资源；`Start.bat -Editor -SkipVoice` 打开 Godot 编辑器。首次恢复资源后，请在 Godot 编辑器中等待资源导入完成。无参数运行 `Start.bat` 会打开可视化启动窗口，显示各服务状态和错误日志。完整语音需要先按 [语音说明](VOICE.md) 安装本地依赖。

初次使用轻量离线语音时，可先运行 `Start.bat -SkipVoice`，在课堂的语音模型设置中选择并保存 Style-Bert-VITS2 ONNX。之后直接运行 `Start.bat` 时会跳过 GPT-SoVITS、WSL 和语音代理，轻量服务会在首次需要合成时自动启动。切回完整版时，如果语音代理尚未运行，请重新运行 `Start.bat`。

Core 默认监听 `127.0.0.1:8765`，Proxy 为 `127.0.0.1:8766`。如果另一套 Stage 已占用 Core 端口，可在本机 `config/runtime_config.json` 中将 `port` 设为一个空闲端口，启动器会将游戏连接到该端口。在课堂设置中填写自己的 OpenAI 兼容 Chat Completions 服务 Base URL、Model ID 和 API Key，测试连接后保存。Base URL 不追加 `/chat/completions`。只启用文字模式时无需启动 Proxy。

通过 Start 入口运行时，Godot 偏好和 Core 存档保存在被忽略的 `userdata/`。模型 API 设置为本机明文配置，不应上传或作为反馈附件发送。`config/runtime_config.example.json` 是空模板；可手动复制为被忽略的 `config/runtime_config.json`。不需要替换源码里的密钥。

可选检索索引放 `corpus/stage_index/`，包含 `manifest.json`、`records.jsonl`、`index.sqlite3` 和 `vectors.npy`。该目录不包含在仓库中；没有索引时 Core 可启动，但不能提供本地证据检索。BGE 索引另需匹配的运行依赖，轻量安装不能直接加载所有嵌入模型。

停止时使用 `Stop.bat`。它先停止本项目的 Core、Proxy 和语音进程，再关闭整个 WSL 以释放虚拟机内存。其他 WSL 发行版和任务也会退出。使用 `Stop.bat -DryRun` 可预览操作。Godot 游戏和编辑器窗口可自行关闭。
