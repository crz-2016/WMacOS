# 只读状态免管理员，运行证据留在用户目录

当前实现把 `status` 也放在管理员门禁后，而真实安装验收证据又容易混入仓库。我们决定：`status` 是无管理员门槛的只读命令，`install / enable / disable / uninstall / rollback` 才需要管理员；`status` 输出 JSON，每个 **能力组件** 至少包含 `name`、`state`、`reason`、`risk`、`dependencies` 和相关工具状态，作为 CLI 测试与真实验收的共同契约。真实安装证据按时间戳写入 `%LOCALAPPDATA%\MacThemeHighFid\evidence\<timestamp>\`，仓库只保留测试脚本和证据格式约定。

**Considered Options**

- 所有命令统一要求管理员：实现简单，但只读检查被阻断，排查体验差。
- 证据提交进仓库：便于分享，但携带机器路径、截图和日志噪声，污染源码历史。

**Consequences**

- `status` 实现不能调用任何需要写入的路径或注册表操作。
- 测试脚本必须验证无管理员场景下 `status` 仍可运行。
- 验收工具需要约定证据目录结构和清单文件，但不依赖仓库内保留机器证据。
