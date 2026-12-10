# 交互层采用 AutoHotkey 便携脚本，不引入 Rainmeter 或 .NET

**交互层** 第一版采用 AutoHotkey v2 便携脚本，配合 Windows 内置 `.theme` 文件，不引入 Rainmeter Portable，也不自研 .NET/WPF 托盘程序。Rainmeter 的完全静默 Portable 安装需要管理员，会破坏 **用户级安装** 约束；.NET/WPF 方案开发量最大且当前机器有运行时但没有 SDK。AutoHotkey 有官方免安装 zip，能编译成独立 exe，严格满足免管理员、用户目录部署和一键 **回滚**，代价是视觉渲染上限低于自研 .NET 程序，后续需要更高保真时可增量替换。
