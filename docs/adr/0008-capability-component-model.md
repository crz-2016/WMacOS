# 以用户可见能力建模高保真组件

当前实现按脚本暴露组件（Rainmeter、Dock、Windhawk 等），把底层运行时和用户可见能力混在一起；状态又只有布尔式开关，无法表达“已安装但未启用”或“不可用但有原因”。我们决定：顶层按 **能力组件** 建模，边界为用户可见能力；Rainmeter、Windhawk、AutoHotkey 等作为底层运行时，不直接成为普通用户操作对象。每个能力组件使用统一 **组件状态**（`not-installed` / `installed` / `enabled` / `disabled` / `unavailable`，并附 reason），CLI 提供 `install / status / enable / disable / uninstall`，其中 `enable / disable / uninstall` 支持可选 `--component`，不带参数时作用于全部组件。存储上采用一个总 manifest、每个组件独立 state 文件、独立回滚快照。

**Considered Options**

- 继续按内部脚本暴露组件：改动少，但用户看到的是实现细节，无法稳定表达“能力开没开”。
- 用单个布尔值表示状态：简单，但无法区分安装、启用、停用和不可用原因。
- 所有状态塞进一个文件：读取简单，但组件间耦合和损坏半径过大。

**Consequences**

- `status` 输出成为验收核心：必须逐组件显示状态和 reason。
- 组件之间存在依赖顺序，例如 Rainmeter 运行时必须先于 Dock 等视觉组件；CLI 必须显式处理依赖，而不是依赖安装循环顺序。
- 现有实现需要迁移：旧组件配置要映射到新的能力组件边界，旧布尔状态要转成新状态枚举。
