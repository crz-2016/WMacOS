featureFile := A_ScriptDir "\features.ini"
dockEnabled := IniRead(featureFile, "Features", "Dock", "1")
launchpadEnabled := IniRead(featureFile, "Features", "Launchpad", "1")
spotlightEnabled := IniRead(featureFile, "Features", "Spotlight", "1")
controlsEnabled := IniRead(featureFile, "Features", "WindowControls", "1")
menuEnabled := IniRead(featureFile, "Features", "MenuBar", "1")

dockY := A_ScreenHeight - 48
controlsX := A_ScreenWidth - 104

dockGui := Gui("+AlwaysOnTop -Caption +ToolWindow", "MacThemeDock")
dockGui.BackColor := "EDE8E8"
dockGui.Add("Button", "x8 y6 w90 h28", "Explorer").OnEvent("Click", LaunchExplorer)
dockGui.Add("Button", "x106 y6 w90 h28", "Settings").OnEvent("Click", OpenSettings)
if (dockEnabled = "1") {
    dockGui.Show("x0 y" dockY)
    SetWindowRounding(dockGui.Hwnd, 14)
}

menuGui := Gui("+AlwaysOnTop -Caption +ToolWindow", "MacThemeMenuBar")
menuGui.BackColor := "F7F5F5"
menuGui.Add("Text", "x12 y8 w160", "MacTheme")
menuGui.Add("Text", "x" (A_ScreenWidth - 150) " y8 w130 Right", "MacTheme")
if (menuEnabled = "1")
    menuGui.Show("x0 y0 w" A_ScreenWidth " h30")

launchpadGui := Gui("+ToolWindow", "MacThemeLaunchpad")
launchpadGui.BackColor := "F7F5F5"
launchpadGui.Add("Button", "x20 y20", "Explorer").OnEvent("Click", LaunchExplorer)
launchpadGui.Add("Button", "x150 y20", "Notepad").OnEvent("Click", LaunchNotepad)
launchpadGui.Add("Button", "x280 y20", "Calculator").OnEvent("Click", LaunchCalculator)

spotlightGui := Gui("+ToolWindow", "MacThemeSpotlight")
spotlightGui.BackColor := "FFFFFF"
spotlightEdit := spotlightGui.Add("Edit", "x10 y10 w360 h24")
spotlightGui.Add("Button", "x380 y10", "Run").OnEvent("Click", SpotlightRun)

controlsGui := Gui("+AlwaysOnTop -Caption +ToolWindow", "MacThemeWindowControls")
controlsGui.BackColor := "F7F5F5"
controlsGui.Add("Button", "x4 y4 w28 h24", "x").OnEvent("Click", CloseTarget)
controlsGui.Add("Button", "x36 y4 w28 h24", "-").OnEvent("Click", MinimizeTarget)
controlsGui.Add("Button", "x68 y4 w28 h24", "+").OnEvent("Click", MaximizeTarget)
if (controlsEnabled = "1")
    controlsGui.Show("x" controlsX " y0")

owned := Map()
owned.Set(dockGui.Hwnd, 1)
owned.Set(menuGui.Hwnd, 1)
owned.Set(launchpadGui.Hwnd, 1)
owned.Set(spotlightGui.Hwnd, 1)
owned.Set(controlsGui.Hwnd, 1)
targetHwnd := 0

SetTimer(UpdateTarget, 200)

UpdateTarget() {
    global targetHwnd, owned
    try {
        hwnd := WinGetID("A")
    } catch {
        hwnd := 0
    }
    if (hwnd && !owned.Has(hwnd))
        targetHwnd := hwnd
}

^!l:: {
    if (launchpadEnabled = "1")
        launchpadGui.Show("Center")
}

^!Space:: {
    if (spotlightEnabled = "1")
        spotlightGui.Show("Center")
}

LaunchExplorer(*) {
    Run("explorer.exe")
}

LaunchNotepad(*) {
    Run("notepad.exe")
}

LaunchCalculator(*) {
    Run("calc.exe")
}

OpenSettings(*) {
    Run("powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"" A_ScriptDir "\..\scripts\settings.ps1`"")
}

SpotlightRun(*) {
    global spotlightEdit, spotlightGui
    if (spotlightEdit.Value != "")
        Run(spotlightEdit.Value)
    spotlightGui.Hide()
}

CloseTarget(*) {
    global targetHwnd
    if (targetHwnd != 0 && WinExist("ahk_id " targetHwnd)) {
        try {
            WinClose("ahk_id " targetHwnd)
        } catch {
            targetHwnd := 0
        }
    }
}

MinimizeTarget(*) {
    global targetHwnd
    if (targetHwnd != 0 && WinExist("ahk_id " targetHwnd)) {
        try {
            WinMinimize("ahk_id " targetHwnd)
        } catch {
            targetHwnd := 0
        }
    }
}

MaximizeTarget(*) {
    global targetHwnd
    if (targetHwnd != 0 && WinExist("ahk_id " targetHwnd)) {
        try {
            WinMaximize("ahk_id " targetHwnd)
        } catch {
            targetHwnd := 0
        }
    }
}

SetWindowRounding(hwnd, radius) {
    WinGetPos(&x, &y, &w, &h, "ahk_id " hwnd)
    region := DllCall("CreateRoundRectRgn", "Int", 0, "Int", 0, "Int", w, "Int", h, "Int", radius, "Int", radius, "Ptr")
    if (region)
        DllCall("SetWindowRgn", "Ptr", hwnd, "Ptr", region, "Int", true)
}
