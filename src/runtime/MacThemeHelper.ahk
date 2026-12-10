#Persistent
SysGet, screenWidth, 0
SysGet, screenHeight, 1
featureFile := A_ScriptDir "\features.ini"
dockEnabled := IniRead(featureFile, "Features", "Dock", "1")
launchpadEnabled := IniRead(featureFile, "Features", "Launchpad", "1")
spotlightEnabled := IniRead(featureFile, "Features", "Spotlight", "1")
controlsEnabled := IniRead(featureFile, "Features", "WindowControls", "1")
menuEnabled := IniRead(featureFile, "Features", "MenuBar", "1")
dockY := screenHeight - 48
controlsX := screenWidth - 104

Gui, Dock: Color, 1C1C1E
Gui, Dock: +AlwaysOnTop -Caption +ToolWindow
Gui, Dock: Add, Button, x8 y6 w90 h28 gLaunchExplorer, Explorer
Gui, Dock: Add, Button, x106 y6 w90 h28 gOpenSettings, Settings
if (dockEnabled = "1")
    Gui, Dock: Show, x0 y%dockY%, MacThemeDock

Gui, MenuBar: Color, F5F7FA
Gui, MenuBar: +AlwaysOnTop -Caption +ToolWindow
Gui, MenuBar: Add, Text, x12 y8 w160, MacTheme
if (menuEnabled = "1")
    Gui, MenuBar: Show, x0 y0 w%screenWidth% h30, MacThemeMenuBar

Gui, Launchpad: Color, F5F7FA
Gui, Launchpad: Add, Button, x20 y20 gLaunchExplorer, Explorer
Gui, Launchpad: Add, Button, x150 y20 gLaunchNotepad, Notepad
Gui, Launchpad: Add, Button, x280 y20 gLaunchCalculator, Calculator

Gui, Spotlight: Color, FFFFFF
Gui, Spotlight: Add, Edit, x10 y10 w360 h24 vSpotlightQuery
Gui, Spotlight: Add, Button, x380 y10 gSpotlightRun, Run

Gui, Controls: Color, F5F7FA
Gui, Controls: +AlwaysOnTop -Caption +ToolWindow
Gui, Controls: Add, Button, x4 y4 w28 h24 gCloseActiveWindow, x
Gui, Controls: Add, Button, x36 y4 w28 h24 gMinimizeActiveWindow, -
Gui, Controls: Add, Button, x68 y4 w28 h24 gMaximizeActiveWindow, +
if (controlsEnabled = "1")
    Gui, Controls: Show, x%controlsX% y0, MacThemeWindowControls

~#l::
if (launchpadEnabled = "1")
    Gui, Launchpad: Show, Center, MacThemeLaunchpad
return

~#Space::
if (spotlightEnabled = "1")
    Gui, Spotlight: Show, Center, MacThemeSpotlight
return

LaunchExplorer:
Run, explorer.exe
return

LaunchNotepad:
Run, notepad.exe
return

LaunchCalculator:
Run, calc.exe
return

OpenSettings:
Run, powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%A_ScriptDir%\..\scripts\settings.ps1"
return

SpotlightRun:
Gui, Spotlight: Submit, NoHide
Run, %spotlightQuery%
Gui, Spotlight: Hide
return

CloseActiveWindow:
WinClose, A
return

MinimizeActiveWindow:
WinMinimize, A
return

MaximizeActiveWindow:
WinMaximize, A
return

GuiClose:
ExitApp
return
