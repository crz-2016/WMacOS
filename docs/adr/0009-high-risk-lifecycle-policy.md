# 高风险组件显式确认，依赖图执行，失败分级

高保真组件的风险不同：Rainmeter 视觉层、TranslucentTB、系统资源可低风险处理；Windhawk 等注入类 **高风险组件** 会影响多个系统进程，ShellMods 和 SystemAssets 失败会破坏整体一致性。我们决定：`install` 默认只安装低风险能力组件；高风险组件默认不安装，用户显式 `enable ShellMods --confirm-high-risk` 时先安装再启用；高风险卸载同样需要 `--confirm-high-risk`。组件依赖在 manifest 中显式声明，由 CLI 拓扑执行。低风险组件失败时记录原因并继续，最后汇总返回非 0；高风险组件或 SystemAssets 失败时立即中止，并回滚已执行部分。

**Considered Options**

- 交互弹窗确认高风险操作：对人工友好，但真实安装验收和自动化无法稳定运行。
- 依赖靠安装循环顺序隐式保证：代码短，但顺序变化时会产生难查的半安装状态。
- 所有组件失败即中止：安全，但单个低风险视觉组件失败会阻断整体安装。

**Consequences**

- `status` 必须显示组件状态、reason 和是否为高风险组件。
- CLI 必须支持拓扑排序和部分失败汇总，而不是简单遍历脚本。
- 高风险组件的 `enable` 与 `uninstall` 在自动化脚本中必须显式带 flag，否则应拒绝执行。
