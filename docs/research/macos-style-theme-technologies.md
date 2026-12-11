# macOS 风格主题技术调研（Windows 高保真方向）

调研日期：2026-12-11。范围：面向 Windows 用户实现「macOS 风格桌面主题」的主流技术栈，并对照原生 macOS 的官方主题能力。方法：仅使用一手来源（官方文档、官方 GitHub 仓库/源码、官方 API、官方产品页）；每条结论均附来源 URL 与原文短引。本文件为只读调研产物，不构成实现决策。

## 1. Windows 内置 `.theme` / Visual Styles / MSStyles

- `.theme` 本质是 INI 文本配置：*“A .theme file is a .ini text file that is divided into sections, which specify visual elements that appear on a Windows desktop.”* — https://learn.microsoft.com/en-us/windows/win32/controls/themesfileformat-overview
- 可改范围（官方列出的区段）：`[Theme]` 名称/品牌图、颜色（`[Control Panel\Colors]`）、光标（`[Control Panel\Cursors]`）、壁纸与幻灯片（`[Control Panel\Desktop]`/`[Slideshow]`）、系统 metrics（窗口边框、图标高度、滚动条宽度）、视觉样式（`.msstyles` 路径/颜色/尺寸/透明）、声音（`[Sounds]`/`[AppEvents]`）、屏幕保护程序（`[Boot]`，但官方注明 *“Screen Savers are deprecated in the Windows 10 Anniversary Update and beyond.”*）。同前 URL。
- 必需区段：`[Control Panel\Desktop]`、`[VisualStyles]`、`[MasterThemeSelector]`；缺失任一则 *“the system ignores your Theme and does not display the Theme in Control Panel.”* — 同前 URL。
- 视觉样式只影响通用控件：*“Visual styles changes the appearance of common controls based on the theme chosen by the user.”*；Windows 8 起 *“visual styles can't be turned off, Windows Classic mode no longer exists”*。 — https://learn.microsoft.com/en-us/windows/win32/controls/themes-overview
- 关键限制：官方未提供安装/替换系统级 `.msstyles` 的受支持路径；文档只说明在 `[VisualStyles]` 中给出 `Path`，并警告 *“If you supply a path, you should remove the metrics and color sections from the .theme file. Failing to remove the metric and color sections can cause Windows or applications to have drawing problems.”*；Aero 样式下 *“you should avoid overriding the default values”*（颜色区段）。 — https://learn.microsoft.com/en-us/windows/win32/controls/themesfileformat-overview

**结论**：`.theme` 适合承载「视觉层」的壁纸、光标、声音、颜色方案与系统指标；它不能改变任务栏/开始菜单的形状与行为，也不能提供类似 macOS Dock 的交互层。`.msstyles` 系统级替换在官方文档中没有受支持方案，属于高风险探索。

## 2. Rainmeter 皮肤

- 定位：*“Rainmeter displays customizable skins, like memory and battery charge, RSS feeds and weather forecasts, right on your desktop.”* 且 *“Rainmeter is at once an application and a toolkit.”* — https://docs.rainmeter.net/manual/
- 皮肤格式：*“A skin is stored as a named .ini text file e.g. SkinName.ini in its own named folder within Skins”*；*“The SkinName.ini file is written as a standard INI file”*，格式为 `[Section]` / `Key=Value`。区段包括 `[Rainmeter]`、`[Variables]`、Measures、Meters、MeterStyles、`[Metadata]`；*“A skin must have at least one meter.”* — https://docs.rainmeter.net/manual/skins/
- 数据/显示分工：*“Measures and plugins gather information from the system or the internet, and meters display things, with many different meter types and practically unlimited control over style.”* — https://docs.rainmeter.net/manual/
- 交互：*“Bangs are action commands that control various aspects of skins and Rainmeter. They are executed when used with action options in the skin.”*；可从命令行调用。示例 `!SetWallpaper`、`!SetClip`、`!SetOption`、`!Toggle`。 — https://docs.rainmeter.net/manual/bangs
- Lua：官方手册列出 *“extend Rainmeter's functionality using the Lua Scripting language”*；Lua 可通过 `SKIN:Bang('!UpdateMeter', ...)` 等触发 Bang。 — https://docs.rainmeter.net/manual/ 、 https://docs.rainmeter.net/manual/lua-scripting

**结论**：Rainmeter 是「.ini 声明式皮肤 + Lua 逻辑 + Bang 动作」的桌面 overlay 工具包，适合小组件、时钟、自定义 Dock 外观；它不替换 Explorer 外壳，也不是系统级主题引擎。

## 3. Windhawk Mods

- 源码语言与编译：*“Each mod is a single C++ file which is compiled into a dynamic library.”*；*“As of version 1.7, Windhawk uses Clang 20 (mingw-w64 toolchain) and compiles the mods in C++23 mode.”* — https://github.com/ramensoftware/windhawk/wiki/Creating-a-new-mod
- 加载模型：*“After it's compiled, the mod is loaded by the Windhawk engine which calls the mod's callback functions and provides API functions that the mod can use.”*；*“The mod is loaded in the context of the processes that the mod targets.”*，通过 `@include`/`@exclude` 决定注入哪些进程，回调含 `Wh_ModInit()` 等。 — 同前 URL
- 产品定位与安装：*“Customize the Windows taskbar, Start menu, File Explorer and more with community-made mods, or create your own in C++.”*；*“The source code of every mod is available to view before installing it.”*；*“Download the installer from the official website or from GitHub Releases. The installer can also extract a portable version.”*；支持 `winget install --id RamenSoftware.Windhawk`。 — https://github.com/ramensoftware/windhawk
- 典型 mods：Windows 11 任务栏/开始菜单/资源管理器主题、任务栏高度与图标大小、垂直任务栏、时钟自定义等。 — 同前 URL

**结论**：Windhawk 是 C++ 单文件 mod，由引擎编译成 DLL 后注入目标进程并通过 hook 改变行为。它能力最强但也最脆弱：与进程内部实现和 Windows 版本强耦合，随系统更新易失效，属于「系统级改造/辅助运行时」范畴。

## 4. TranslucentTB

- 功能：*“A lightweight (uses a few MB of RAM and almost no CPU) utility that makes the Windows taskbar translucent/transparent on Windows 10 and Windows 11.”*；带 alpha 颜色选择器。 — https://github.com/TranslucentTB/TranslucentTB
- 任务栏状态：Normal / Opaque / Clear / Blur / Acrylic（*“Taskbar states (choose one - color can be customized on every state except Normal)”*）；动态模式：Visible window / Maximized window / Start opened / Search opened / Task View opened，各自可配置状态与颜色。 — 同前 URL
- 实现栈（一手证据）：GitHub 官方 language API 返回 `{"C++":540809,"C":4928,"PowerShell":4751,"CMake":2378}`，C++ 占约 97.8% — https://api.github.com/repos/TranslucentTB/TranslucentTB/languages 。官方仓库结构含 `Xaml`、`ExplorerHooks`、`ExplorerTAP`、`AppPackage`、`vcpkg`、`WindowsUdk`，README 标签含 `undocumented-windows`、`acrylic`、`blur`，说明其依赖 Windows 内部/未文档化接口与 Explorer 集成。 — https://github.com/TranslucentTB/TranslucentTB
- 分发：Microsoft Store、`TranslucentTB.appinstaller`、仅 Windows 11 的便携 `TranslucentTB.zip`。 — 同前 URL

**结论**：TranslucentTB 是原生 C++ 任务栏外观工具，专注透明/模糊状态切换，是 macOS 风格「毛玻璃任务栏」的常见组件，但不改变任务栏布局、开始菜单或图标。

## 5. Shell 修改工具（ExplorerPatcher / StartAllBack / Stardock WindowBlinds）

- ExplorerPatcher：*“This project aims to enhance the working environment on Windows.”*；安装时 *“It will automatically prompt for elevation, after which it will close explorer.exe and install the necessary files.”*；可切换 Windows 10 风格任务栏、开始菜单、Alt+Tab；*“Note: Some features may be unavailable on some Windows versions.”* — https://github.com/valinet/ExplorerPatcher
- StartAllBack：官方功能包括 *“RESTORE AND IMPROVE TASKBAR”*（图标标签、位置、尺寸、动态半透明）、*“RESTORE AND IMPROVE FILE EXPLORER AND CONTROL PANEL”*、*“RESTORE AND IMPROVE CONTEXT MENUS”*（圆角亚克力）、*“Enjoy Windows 7, Windows 8 and third-party taskbar and start menu styles”*；通过 `winget install StartIsBack.StartAllBack --scope machine` 安装，商业授权；版本日志充斥 *“Fixes for latest Windows updates”* / *“Compatibility fix for newest Insider”*。 — https://www.startallback.com/
- Stardock WindowBlinds：*“Customize the Start menu*, taskbar, window frames, and control buttons on up to five devices.”*；*“WindowBlinds lets you customize desktop interface themes called skins to personalize the look and feel of your desktop.”*；附带 SkinStudio 制作皮肤；*“*Start menu skinning requires Start11”*。 — https://www.stardock.com/products/windowblinds/

**结论**：这类工具是高保真路线的主力：它们替换/挂钩 Explorer 外壳与窗口绘制，能实现任务栏位置、开始菜单、圆角菜单、亚克力、窗口边框等 macOS 观感关键项，但均为系统级改造，需管理员、付费或持续跟进 Windows 版本，回滚复杂。

## 6. AutoHotkey 与小型 overlay 助手

- AutoHotkey 官方 v2 文档列出的能力：*“How to write hotkeys”*、*“How to send keystrokes”*、*“How to run programs”*、*“How to manage windows”*、Hotstrings/auto-replace、Remapping keys。 — https://www.autohotkey.com/docs/v2/
- 独立可执行：*“Once a script is compiled, it becomes a standalone executable; that is, AutoHotkey.exe is not required in order to run the script.”*；EXE 含解释器、脚本与 `#Include`/`FileInstall` 资源。 — https://www.autohotkey.com/docs/v2/Scripts.htm#ahk2exe
- 官方下载页提供 `Download EXE` / `Download ZIP` / Source code，并注明 *“English documentation is included in the installer and zip downloads.”*；页面未明文写 “portable/免安装”，因此只能确认 ZIP 分发存在，不能据该页断言「官方标注免安装」。 — https://www.autohotkey.com/download/

**结论**：AutoHotkey 实际用途是「交互层」小工具：全局热键、窗口管理、手势/快捷键模拟、启动程序、轻量 overlay；不是主题渲染引擎。对本项目而言，它是低侵入、可编译独立 exe 的辅助运行时。

## 7. Electron / WebView2 / WPF 自建 overlay 或 Dock

- Electron：*“Electron is a framework for building desktop applications using JavaScript, HTML, and CSS.”*，*“By embedding Chromium and Node.js into its binary, Electron allows you to maintain one JavaScript codebase and create cross-platform apps”*。 — https://www.electronjs.org/docs/latest
- WebView2：*“The Microsoft Edge WebView2 control allows you to embed web technologies (HTML, CSS, and JavaScript) in your native apps.”*，*“uses Microsoft Edge as the rendering engine”*。 — https://learn.microsoft.com/en-us/microsoft-edge/webview2/
- WPF：*“a UI framework that's resolution-independent and uses a vector-based rendering engine”*，含 XAML、样式/模板、动画；*“Even though .NET is a cross-platform technology, WPF only runs on Windows.”* — https://learn.microsoft.com/en-us/dotnet/desktop/wpf/overview/

**结论**：三者都能做高自由度的自定义 Dock/overlay（尤其 WPF 的透明窗口与动画、Electron/WebView2 的 Web UI），但只影响自己进程的窗口，无法替代系统任务栏；开发/打包/常驻成本最高。本项目 ADR-0003 已以「缺少 SDK、开发量最大」为由排除 .NET/WPF，该判断与本调研一致。

## 8. 原生 macOS：官方能主题化什么

- Apple 官方 `NSAppearance`：*“An object that manages standard appearance attributes for UI elements in an app.”*、*“appearance objects determine which colors and images AppKit uses when drawing windows, views, and controls.”*；且明确 *“The user chooses the default appearance for the system, but you can override that appearance for all or part of your app.”* — https://developer.apple.com/tutorials/data/documentation/appkit/nsappearance.json
- Apple 官方用户文档「在 Mac 上更改‘外观’设置」：*“在 Mac 上,使用‘外观’设置更改 macOS 的整体外观,以及选取使用滚动条的方式”*；选项包括浅色/深色/自动、Liquid Glass 图标外观滑块、按钮/弹出式菜单颜色、文本高亮颜色、图标与小组件样式、文件夹颜色等。 — https://support.apple.com/zh-cn/guide/mac-help/mchlp1225/mac
- Apple 官方「个性化 MacBook Pro」：*“你可以更改 macOS 的外观。例如,你可以切换到深色模式、更改图标和小组件的样式、自定义文件夹的默认颜色等。”* — https://support.apple.com/zh-cn/guide/macbook-pro/apda66a73c14/mac

**结论**：原生 macOS 的受支持主题能力是「系统提供浅色/深色/强调色等设置 + App 通过 `NSAppearance` 跟随或局部覆盖」。Apple 文档没有提供安装全局主题、强制其他 App 换肤的公开 API；系统级外观改造需要未受支持的方式，不属于官方能力。

## 9. 面向 2026 的实用结论

**主流栈（高保真 macOS 风格 Windows 主题）**

1. 基础视觉层：`.theme` 文件 + 壁纸、图标、光标、声音方案（微软官方格式，无需改系统）。
2. 外壳层：StartAllBack（商业、覆盖任务栏/开始菜单/资源管理器/圆角亚克力）或 ExplorerPatcher（免费、恢复 Win10 外壳）；二者二选一，避免同时挂钩 Explorer 冲突。
3. 质感层：TranslucentTB 负责任务栏透明/模糊与按窗口状态切换。
4. 细粒度行为：Windhawk mods 用于任务栏/开始菜单/资源管理器的具体行为与样式微调。
5. 窗口绘制：WindowBlinds（商业）可给窗口边框/控件换肤，配合 Start11 覆盖开始菜单。
6. 交互层与小组件：AutoHotkey v2（可 Ahk2Exe 编译独立 exe）做热键与窗口操作；Rainmeter 做小组件/自定义 Dock 外观；自建 Dock 才考虑 WPF/Electron/WebView2，成本最高。

**脆弱 / 过于侵入**

- `.msstyles` 系统级替换与 uxtheme 类修改：微软没有受支持路径，官方还警告混用 metrics/colors 会造成绘制问题；不应作为主线。
- 进程注入与函数 hook（Windhawk 类）和 explorer.exe 关闭/替换（ExplorerPatcher/StartAllBack 类）：随 Windows/Insider 更新频繁失效，需管理员/系统级安装，AV 误报与回滚复杂度高；应隔离为「辅助运行时」并记录回滚清单。
- 原生 macOS 的全局主题改造：Apple API 只到 App/窗口/视图级外观与用户设置，系统级换肤不受支持，不能照搬到 Windows 方案预期中。

**与本项目文档的关系**

- ADR-0005（转向高保真）允许管理员、第三方 shell/任务栏工具与系统级图标/光标/声音替换，与上述主流栈一致，取代 ADR-0001/0003 的默认约束。
- ADR-0003（AutoHotkey 便携交互层）在交互层仍成立；但其中「Rainmeter 完全静默 Portable 安装需要管理员」这一理由未能通过本次查阅的一手来源验证，建议作为内部经验而非外部事实引用。
- 术语对齐 `GLOSSARY.md`：上述组件分别落在「视觉层」「交互层」「辅助运行时」「系统级改造」「回滚清单」边界内。

## 来源清单

- https://learn.microsoft.com/en-us/windows/win32/controls/themesfileformat-overview
- https://learn.microsoft.com/en-us/windows/win32/controls/themes-overview
- https://docs.rainmeter.net/manual/
- https://docs.rainmeter.net/manual/skins/
- https://docs.rainmeter.net/manual/bangs
- https://docs.rainmeter.net/manual/lua-scripting
- https://github.com/ramensoftware/windhawk/wiki/Creating-a-new-mod
- https://github.com/ramensoftware/windhawk
- https://github.com/TranslucentTB/TranslucentTB
- https://api.github.com/repos/TranslucentTB/TranslucentTB/languages
- https://github.com/valinet/ExplorerPatcher
- https://www.startallback.com/
- https://www.stardock.com/products/windowblinds/
- https://www.autohotkey.com/docs/v2/
- https://www.autohotkey.com/docs/v2/Scripts.htm#ahk2exe
- https://www.autohotkey.com/download/
- https://www.electronjs.org/docs/latest
- https://learn.microsoft.com/en-us/microsoft-edge/webview2/
- https://learn.microsoft.com/en-us/dotnet/desktop/wpf/overview/
- https://developer.apple.com/tutorials/data/documentation/appkit/nsappearance.json
- https://support.apple.com/zh-cn/guide/mac-help/mchlp1225/mac
- https://support.apple.com/zh-cn/guide/macbook-pro/apda66a73c14/mac
