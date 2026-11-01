#Requires AutoHotkey v2.0

; ==========================
; ГЛОБАЛЬНЫЕ НАСТРОЙКИ ПО УМОЛЧАНИЮ
; ==========================

global loadX  := 50
global loadY  := 500
global loadColor := 0x000000     ; цвет пикселя загрузки (чёрный экран)

global btn1 := [957, 728]        ; координаты трёх кнопок меню (как в твоём старом скрипте)
global btn2 := [656, 374]
global btn3 := [920, 547]

global InvKey := "Tab"           ; клавиша открытия инвентаря

global gStartHotkey := "F6"
global gStopHotkey  := "F7"

global gIsBotRunning := false
global gChecks := []             ; список всех проверок: {Enabled, Name, X, Y, ColorInt}

global gGuiMain
global gGuiSettings
global gCheckCtrls := []         ; массив контролов для каждой проверки в окне настроек
global MAX_CHECKS := 10
global gRowStartY := 0
global gRowHeight := 36
global gOpGap := 0
global gColDrag := 0, gColEnabled := 0, gColOp := 0, gColName := 0, gColX := 0, gColY := 0, gColColor := 0, gColBtn := 0
global gConfigFile := A_ScriptDir . "\noita_reload.ini"
global gPickTarget := {Kind: "", Index: 0} ; текущий режим захвата пикселя
global gDragInfo := {Active: false, SourceIdx: 0}

CoordMode("Pixel", "Screen")
CoordMode("Mouse", "Screen")

; ==========================
; ЗАПУСК
; ==========================

LoadConfigFromFile()
CreateMainGui()
BindHotkeys(gStartHotkey, gStopHotkey)

; глобальный хоткей для захвата пикселя
^!p::CapturePixel()

; перехват клика по хэндлу перетаскивания строк
OnMessage(0x201, DragLButtonDown) ; WM_LBUTTONDOWN

return


; ==========================
; ГЛАВНОЕ ОКНО
; ==========================

CreateMainGui() {
    global gGuiMain, gStartHotkey, gStopHotkey

    gGuiMain := Gui("+AlwaysOnTop", "Noita Reload")
    gGuiMain.BackColor := "F4F6FA"
    gGuiMain.SetFont("s10", "Segoe UI")
    gGuiMain.SetFont("s18 Bold c17233B")
    gGuiMain.Add("Text", "x20 y18 w400 h34", "Noita Reload")
    gGuiMain.SetFont("s9 Norm c63748A")
    gGuiMain.Add("Text", "x21 y54 w400 h22", "Проверка условий и перезапуск забега")

    gGuiMain.SetFont("s9 c17233B")
    gGuiMain.Add("GroupBox", "x20 y87 w410 h91", "Управление")
    gGuiMain.Add("Text", "x35 y117 w90 h22", "Запуск")
    gGuiMain.Add("Edit", "x98 y113 w82 h26 vStartKey", gStartHotkey)
    gGuiMain.Add("Text", "x209 y117 w90 h22", "Остановка")
    gGuiMain.Add("Edit", "x300 y113 w110 h26 vStopKey", gStopHotkey)
    gGuiMain.SetFont("s9 c63748A")
    gGuiMain.Add("Text", "x35 y148 w375 h20", "Захват пикселя: Ctrl+Alt+P")

    gGuiMain.SetFont("s10 Bold c176B43")
    gGuiMain.Add("Text", "x20 y194 w410 h27 vStatusText", "Статус: Ожидание")
    gGuiMain.SetFont("s9 Norm c17233B")
    btnStart    := gGuiMain.Add("Button", "x20 y231 w128 h34", "Запустить")
    btnStop     := gGuiMain.Add("Button", "x158 y231 w128 h34", "Остановить")
    btnSettings := gGuiMain.Add("Button", "x296 y231 w134 h34", "Настройки")
    btnExit     := gGuiMain.Add("Button", "x320 y277 w110 h28", "Выход")

    btnSettings.OnEvent("Click", ShowSettingsGui)
    btnStart.OnEvent("Click", StartFromGui)
    btnStop.OnEvent("Click", (*) => StopBot())
    btnExit.OnEvent("Click", (*) => ExitApp())

    gGuiMain.OnEvent("Close", (*) => ExitApp())

    gGuiMain.Show("w450 h315")
}

UpdateStatus(text) {
    global gGuiMain
    try gGuiMain["StatusText"].Value := "Статус: " . text
}

StartFromGui(*) {
    global gGuiMain

    gGuiMain.Submit(false)
    startKey := gGuiMain["StartKey"].Value
    stopKey  := gGuiMain["StopKey"].Value

    if (startKey = "")
        startKey := "F6"
    if (stopKey = "")
        stopKey := "F7"

    if !BindHotkeys(startKey, stopKey)
        return
    StartBot()
}

; ==========================
; ПРИВЯЗКА ГОРЯЧИХ КЛАВИШ
; ==========================

BindHotkeys(startKey, stopKey) {
    global gStartHotkey, gStopHotkey
    static prevStart := ""
    static prevStop  := ""

    startKey := Trim(startKey)
    stopKey := Trim(stopKey)
    if (startKey = stopKey) {
        MsgBox("Для запуска и остановки нужны разные клавиши.")
        return false
    }

    if (prevStart != "")
        Hotkey(prevStart, "Off")
    if (prevStop != "")
        Hotkey(prevStop, "Off")

    try {
        Hotkey(startKey, StartHotkeyHandler, "On")
        Hotkey(stopKey, StopHotkeyHandler, "On")
    } catch as err {
        try Hotkey(startKey, "Off")
        try Hotkey(stopKey, "Off")
        if (prevStart != "")
            Hotkey(prevStart, StartHotkeyHandler, "On")
        if (prevStop != "")
            Hotkey(prevStop, StopHotkeyHandler, "On")
        MsgBox("Не удалось назначить горячие клавиши: " . err.Message)
        return false
    }

    prevStart     := startKey
    prevStop      := stopKey
    gStartHotkey  := startKey
    gStopHotkey   := stopKey
    return true
}

StartHotkeyHandler(*) {
    StartBot()
}

StopHotkeyHandler(*) {
    StopBot()
}

; ==========================
; ОКНО НАСТРОЕК
; ==========================

ShowSettingsGui(*) {
    global gGuiSettings

    ; Пересоздаём окно настроек каждый раз, чтобы не оставлять старые контролы.
    if IsSet(gGuiSettings) {
        try gGuiSettings.Destroy()
    }
    gGuiSettings := ""
    CreateSettingsGui()
    FillSettingsFromConfig()
    gGuiSettings.Show("w664 h574")
}

CreateSettingsGui() {
    global gGuiSettings, gCheckCtrls, gRowStartY, gRowHeight
    global gColEnabled, gColOp, gColName, gColX, gColY, gColColor, gColBtn
    global gGuiMain

    gGuiSettings := Gui("+Owner" . gGuiMain.Hwnd . " +AlwaysOnTop", "Настройки Noita Reload")
    gGuiSettings.BackColor := "F4F6FA"
    gGuiSettings.SetFont("s9 c17233B", "Segoe UI")
    gGuiSettings.MarginX := 12
    gGuiSettings.MarginY := 12

    margin := 12
    groupW := 640
    gRowHeight := 32

    gGuiSettings.SetFont("s16 Bold c17233B")
    gGuiSettings.Add("Text", "x12 y12 w630 h30", "Настройки")
    gGuiSettings.SetFont("s9 Norm c63748A")
    gGuiSettings.Add("Text", "x13 y43 w625 h19", "Координаты экрана, цвета и условия проверки")
    gGuiSettings.SetFont("s9 c17233B")
    tabs := gGuiSettings.Add("Tab3", "x12 y69 w640 h445 vSettingsTab", ["Основные", "Проверки"])
    tabs.UseTab(1)

    currentY := 110

    ; --- Общие настройки ---
    gGuiSettings.Add("GroupBox", Format("x{} y{} w{} h100", margin, currentY, groupW), "Общие настройки")
    lineY := currentY + 25
    baseX := margin + 14
    gGuiSettings.Add("Text", Format("x{} y{} w90", baseX, lineY), "Клавиша инв.:")
    gGuiSettings.Add("Edit", Format("x{} y{} w100 vInvKeyEdit", baseX + 95, lineY - 2), InvKey)

    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", baseX + 220, lineY), "Load X:")
    gGuiSettings.Add("Edit", Format("x{} y{} w70 vLoadXEdit", baseX + 280, lineY - 2), loadX)
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", baseX + 365, lineY), "Load Y:")
    gGuiSettings.Add("Edit", Format("x{} y{} w70 vLoadYEdit", baseX + 425, lineY - 2), loadY)

    lineY2 := lineY + 28
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", baseX, lineY2), "Цвет:")
    gGuiSettings.Add("Edit", Format("x{} y{} w100 vLoadColorEdit", baseX + 65, lineY2 - 2), Format("0x{:06X}", loadColor & 0xFFFFFF))
    gGuiSettings.Add("Button", Format("x{} y{} w80", baseX + 170, lineY2 - 3), "Пиксель").OnEvent("Click", (*) => StartPick("load"))

    ; --- Координаты кнопок меню ---
    currentY += 100 + 12
    gGuiSettings.Add("GroupBox", Format("x{} y{} w{} h130", margin, currentY, groupW), "Координаты кнопок меню (после Esc)")

    lineY := currentY + 25
    baseX := margin + 14
    pickBtnX := margin + groupW - 90

    gGuiSettings.Add("Text", Format("x{} y{} w45", baseX, lineY), "Кн.1:")
    gGuiSettings.Add("Text", Format("x{} y{} w18", baseX + 50, lineY), "X:")
    gGuiSettings.Add("Edit", Format("x{} y{} w65 vBtn1X", baseX + 70, lineY - 2), btn1[1])
    gGuiSettings.Add("Text", Format("x{} y{} w18", baseX + 140, lineY), "Y:")
    gGuiSettings.Add("Edit", Format("x{} y{} w65 vBtn1Y", baseX + 160, lineY - 2), btn1[2])
    gGuiSettings.Add("Button", Format("x{} y{} w70", pickBtnX, lineY - 3), "Пиксель").OnEvent("Click", (*) => StartPick("btn1"))

    lineY += 28
    gGuiSettings.Add("Text", Format("x{} y{} w45", baseX, lineY), "Кн.2:")
    gGuiSettings.Add("Text", Format("x{} y{} w18", baseX + 50, lineY), "X:")
    gGuiSettings.Add("Edit", Format("x{} y{} w65 vBtn2X", baseX + 70, lineY - 2), btn2[1])
    gGuiSettings.Add("Text", Format("x{} y{} w18", baseX + 140, lineY), "Y:")
    gGuiSettings.Add("Edit", Format("x{} y{} w65 vBtn2Y", baseX + 160, lineY - 2), btn2[2])
    gGuiSettings.Add("Button", Format("x{} y{} w70", pickBtnX, lineY - 3), "Пиксель").OnEvent("Click", (*) => StartPick("btn2"))

    lineY += 28
    gGuiSettings.Add("Text", Format("x{} y{} w45", baseX, lineY), "Кн.3:")
    gGuiSettings.Add("Text", Format("x{} y{} w18", baseX + 50, lineY), "X:")
    gGuiSettings.Add("Edit", Format("x{} y{} w65 vBtn3X", baseX + 70, lineY - 2), btn3[1])
    gGuiSettings.Add("Text", Format("x{} y{} w18", baseX + 140, lineY), "Y:")
    gGuiSettings.Add("Edit", Format("x{} y{} w65 vBtn3Y", baseX + 160, lineY - 2), btn3[2])
    gGuiSettings.Add("Button", Format("x{} y{} w70", pickBtnX, lineY - 3), "Пиксель").OnEvent("Click", (*) => StartPick("btn3"))

    ; --- Список проверок ---
    tabs.UseTab(2)
    checksTop := 110

    ; колонки таблицы
    gColDrag    := margin + 14
    gColEnabled := gColDrag + 22
    gColOp      := gColEnabled + 32
    gColName    := gColOp + 70
    gColX       := gColName + 170
    gColY       := gColX + 75
    gColColor   := gColY + 75
    gColBtn     := gColColor + 95

    headerY := checksTop + 22
    gGuiSettings.Add("GroupBox", Format("x{} y{} w{} h390", margin, checksTop, groupW), "Проверки пикселей")
    gGuiSettings.Add("Text", Format("x{} y{} w24 Center", gColDrag, headerY), "<>")
    gGuiSettings.Add("Text", Format("x{} y{} w30 Center", gColEnabled, headerY), "Вкл")
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", gColOp, headerY), "И/ИЛИ")
    gGuiSettings.Add("Text", Format("x{} y{} w160", gColName, headerY), "Имя")
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", gColX, headerY), "X")
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", gColY, headerY), "Y")
    gGuiSettings.Add("Text", Format("x{} y{} w80 Center", gColColor, headerY), "Цвет")
    gGuiSettings.Add("Text", Format("x{} y{} w70 Center", gColBtn, headerY), "Пиксель")

    gCheckCtrls := []   ; очищаем

    gRowStartY := headerY + 30
    btnY := 527

    btnAdd := gGuiSettings.Add("Button", Format("x{} y{} w135 h26", margin + 8, 480), "Добавить точку")
    btnAdd.OnEvent("Click", AddCheckRowFromButton)

    tabs.UseTab()
    btnSave := gGuiSettings.Add("Button", Format("x{} y{} w130 h33", 380, btnY), "Сохранить")
    btnClose := gGuiSettings.Add("Button", Format("x{} y{} w130 h33", 522, btnY), "Закрыть")

    btnSave.OnEvent("Click", SaveSettingsFromGui)
    btnClose.OnEvent("Click", (*) => gGuiSettings.Hide())

    gGuiSettings.OnEvent("Close", (*) => gGuiSettings.Hide())
}

FillSettingsFromConfig() {
    global gGuiSettings, gChecks, gCheckCtrls, MAX_CHECKS

    ; общие настройки
    if !IsSet(gGuiSettings)
        return

    gGuiSettings["InvKeyEdit"].Value      := InvKey
    gGuiSettings["LoadXEdit"].Value       := loadX
    gGuiSettings["LoadYEdit"].Value       := loadY
    gGuiSettings["LoadColorEdit"].Value   := Format("0x{:06X}", loadColor & 0xFFFFFF)

    gGuiSettings["Btn1X"].Value := btn1[1]
    gGuiSettings["Btn1Y"].Value := btn1[2]
    gGuiSettings["Btn2X"].Value := btn2[1]
    gGuiSettings["Btn2Y"].Value := btn2[2]
    gGuiSettings["Btn3X"].Value := btn3[1]
    gGuiSettings["Btn3Y"].Value := btn3[2]
    gCheckCtrls := []

    ; пересоздаём строки по текущему gChecks
    if (gChecks.Length = 0) {
        AddCheckRow("")
    } else {
        for check in gChecks {
            AddCheckRow(check.Name, check.X, check.Y
                , Format("0x{:06X}", check.ColorInt & 0xFFFFFF)
                , check.Enabled, check.Op)
        }
    }
}

AddCheckRowFromButton(*) {
    AddCheckRow("")
}

AddCheckRow(name := "", x := "", y := "", color := "0x000000", enabled := true, op := "AND") {
    global gGuiSettings, gCheckCtrls, MAX_CHECKS, gRowStartY, gRowHeight, gOpGap
        , gColDrag, gColEnabled, gColOp, gColName, gColX, gColY, gColColor, gColBtn

    if (gCheckCtrls.Length >= MAX_CHECKS) {
        MsgBox("Достигнуто максимальное число точек: " . MAX_CHECKS)
        return
    }

    idx := gCheckCtrls.Length + 1
    gGuiSettings["SettingsTab"].UseTab(2)
    yPos := gRowStartY + (idx - 1) * (gRowHeight + gOpGap)
    opY := yPos - 2

    row := {}

    baseY := yPos + 2

    row.DragCtrl := gGuiSettings.Add("Text"
        , Format("x{} y{} w22 Center Border +0x200", gColDrag, baseY), "≡")
    row.DragCtrl.OnEvent("Click"
        , (ctrl, *) => BeginDragRow(CtrlToRowIndex(ctrl.Hwnd)))

    row.EnabledCtrl := gGuiSettings.Add("Checkbox"
        , Format("x{} y{} w24 h24", gColEnabled, baseY - 2), "")
    row.EnabledCtrl.Value := enabled

    row.OpCtrl := gGuiSettings.Add("DropDownList"
        , Format("x{} y{} w60", gColOp, opY), ["И", "ИЛИ"])
    row.OpCtrl.Choose(OpIndexFromOp(op))
    if (idx = 1) {
        row.OpCtrl.Enabled := false
        row.OpCtrl.Visible := false
    }

    row.NameCtrl := gGuiSettings.Add("Edit"
        , Format("x{} y{} w150", gColName, yPos - 2), name)

    row.XCtrl := gGuiSettings.Add("Edit"
        , Format("x{} y{} w60", gColX, yPos - 2), x)

    row.YCtrl := gGuiSettings.Add("Edit"
        , Format("x{} y{} w60", gColY, yPos - 2), y)

    row.ColorCtrl := gGuiSettings.Add("Edit"
        , Format("x{} y{} w80", gColColor, yPos - 2), color)

    row.PixelBtn := gGuiSettings.Add("Button"
        , Format("x{} y{} w70", gColBtn, yPos - 2), "Пиксель")

    row.PixelBtn.OnEvent("Click"
        , (ctrl, *) => StartPick("check", CtrlToRowIndex(ctrl.Hwnd)))

    gCheckCtrls.Push(row)

    gGuiSettings["SettingsTab"].UseTab()
    RefreshOpControls()
}

SaveSettingsFromGui(*) {
    SaveSettings(false)
}

SaveSettings(quiet := false) {
    global gGuiSettings, InvKey, loadX, loadY, loadColor
        , btn1, btn2, btn3, gChecks, gCheckCtrls

    if !IsSet(gGuiSettings)
        return false

    gGuiSettings.Submit(false)
    newInvKey := Trim(gGuiSettings["InvKeyEdit"].Value)
    if (newInvKey = "") {
        MsgBox("Укажите клавишу инвентаря.")
        return false
    }

    coords := Map()
    for field in ["LoadXEdit", "LoadYEdit", "Btn1X", "Btn1Y", "Btn2X", "Btn2Y", "Btn3X", "Btn3Y"] {
        if !TryParseInteger(gGuiSettings[field].Value, &number) {
            MsgBox("Некорректная координата: " . field)
            return false
        }
        coords[field] := number
    }
    if !TryParseColor(gGuiSettings["LoadColorEdit"].Value, &newLoadColor) {
        MsgBox("Цвет загрузки должен состоять из 6 шестнадцатеричных цифр.")
        return false
    }

    newChecks := []
    for row in gCheckCtrls {
        name  := Trim(row.NameCtrl.Value)
        xStr  := Trim(row.XCtrl.Value)
        yStr  := Trim(row.YCtrl.Value)
        colStr:= Trim(row.ColorCtrl.Value)
        en    := row.EnabledCtrl.Value

        if (name = "" && xStr = "" && yStr = "")
            continue

        if !TryParseInteger(xStr, &x) || !TryParseInteger(yStr, &y)
            || !TryParseColor(colStr, &color) {
            MsgBox(Format('Проверьте X, Y и цвет точки "{1}".', name))
            return false
        }

        check := {
            Enabled:  en ? true : false,
            Name:     name,
            X:        x,
            Y:        y,
            ColorInt: color,
            Op:       newChecks.Length = 0 ? "AND" : OpFromDisplay(row.OpCtrl.Text)
        }
        newChecks.Push(check)
    }

    InvKey := newInvKey
    loadX := coords["LoadXEdit"]
    loadY := coords["LoadYEdit"]
    loadColor := newLoadColor
    btn1 := [coords["Btn1X"], coords["Btn1Y"]]
    btn2 := [coords["Btn2X"], coords["Btn2Y"]]
    btn3 := [coords["Btn3X"], coords["Btn3Y"]]
    gChecks := newChecks

    try SaveConfigToFile()
    catch as err {
        MsgBox("Не удалось сохранить настройки: " . err.Message)
        return false
    }
    if !quiet
        MsgBox("Настройки сохранены. Точек: " . gChecks.Length)
    return true
}

TryParseInteger(value, &number) {
    value := Trim(String(value))
    if !RegExMatch(value, "^-?\d+$")
        return false
    try number := Integer(value)
    catch
        return false
    return true
}

TryParseColor(value, &number) {
    value := Trim(String(value))
    if !RegExMatch(value, "i)^(?:0x)?[0-9a-f]{6}$")
        return false
    number := ColorStringToInt(value)
    return true
}

ColorStringToInt(str, default := 0x000000) {
    str := Trim(str)
    if (str = "")
        return default
    if !(SubStr(str, 1, 2) = "0x" || SubStr(str, 1, 2) = "0X")
        str := "0x" . str
    try
        return Integer(str)
    catch
        return default
}

ParseIntSafe(val, fallback := 0) {
    if !IsSet(val)
        return fallback
    try
        val := Trim(String(val))
    catch
        return fallback
    if (val = "")
        return fallback
    try
        return Integer(val)
    catch
        return fallback
}

GetPixelRGB(x, y) {
    return PixelGetColor(x, y, "RGB")
}

NormalizeOp(op) {
    op := StrUpper(Trim(op))
    return (op = "OR" || op = "ИЛИ") ? "OR" : "AND"
}

OpToDisplay(op) {
    return NormalizeOp(op) = "OR" ? "ИЛИ" : "И"
}

OpFromDisplay(display) {
    return NormalizeOp(display)
}

OpIndexFromOp(op) {
    return NormalizeOp(op) = "OR" ? 2 : 1
}

CtrlToRowIndex(hwnd) {
    global gCheckCtrls
    idx := 0
    for row in gCheckCtrls {
        idx++
        if (row.DragCtrl.Hwnd = hwnd
            || row.EnabledCtrl.Hwnd = hwnd
            || row.OpCtrl.Hwnd = hwnd
            || row.NameCtrl.Hwnd = hwnd
            || row.XCtrl.Hwnd = hwnd
            || row.YCtrl.Hwnd = hwnd
            || row.ColorCtrl.Hwnd = hwnd
            || row.PixelBtn.Hwnd = hwnd) {
            return idx
        }
    }
    return 0
}

RefreshOpControls() {
    global gCheckCtrls
    idx := 0
    for row in gCheckCtrls {
        idx++
        if (idx = 1) {
            try {
                row.OpCtrl.Enabled := false
                row.OpCtrl.Visible := false
            }
        } else {
            try {
                row.OpCtrl.Enabled := true
                row.OpCtrl.Visible := true
            }
        }
    }
}

SwapRowValues(idxA, idxB) {
    global gCheckCtrls
    if (idxA = idxB)
        return
    rowA := gCheckCtrls[idxA]
    rowB := gCheckCtrls[idxB]

    tmp := rowA.EnabledCtrl.Value
    rowA.EnabledCtrl.Value := rowB.EnabledCtrl.Value
    rowB.EnabledCtrl.Value := tmp

    tmp := rowA.OpCtrl.Value
    rowA.OpCtrl.Value := rowB.OpCtrl.Value
    rowB.OpCtrl.Value := tmp

    tmp := rowA.NameCtrl.Value
    rowA.NameCtrl.Value := rowB.NameCtrl.Value
    rowB.NameCtrl.Value := tmp

    tmp := rowA.XCtrl.Value
    rowA.XCtrl.Value := rowB.XCtrl.Value
    rowB.XCtrl.Value := tmp

    tmp := rowA.YCtrl.Value
    rowA.YCtrl.Value := rowB.YCtrl.Value
    rowB.YCtrl.Value := tmp

    tmp := rowA.ColorCtrl.Value
    rowA.ColorCtrl.Value := rowB.ColorCtrl.Value
    rowB.ColorCtrl.Value := tmp
}

BeginDragRow(idx) {
    global gCheckCtrls
    if (idx <= 0 || idx > gCheckCtrls.Length)
        return

    ToolTip("Перетащи строку вверх/вниз для изменения порядка")
    target := idx

    while GetKeyState("LButton", "P") {
        MouseGetPos(, , , &ctrlHwnd, 2)
        newIdx := CtrlToRowIndex(ctrlHwnd)
        if (newIdx && newIdx != target)
            target := newIdx
        Sleep(20)
    }

    ToolTip("")

    if (target != idx) {
        SwapRowValues(idx, target)
        RefreshOpControls()
    }
}

DragLButtonDown(wParam, lParam, msg, hwnd) {
    global gCheckCtrls
    MouseGetPos(, , , &ctrlHwnd, 2)
    idx := CtrlToRowIndex(ctrlHwnd)
    if (!idx)
        return
    row := gCheckCtrls[idx]
    if (row.HasOwnProp("DragCtrl") && row.DragCtrl.Hwnd = ctrlHwnd)
        BeginDragRow(idx)
}

; ==========================
; ОСНОВНОЙ БОТ
; ==========================

StartBot() {
    global gIsBotRunning, gChecks, gGuiMain, gGuiSettings, gStartHotkey, gStopHotkey
    global InvKey, loadX, loadY, loadColor

    if (gIsBotRunning)
        return

    ; на всякий случай сохраняем настройки, если окно настроек открыто
    if IsSet(gGuiSettings) && IsWindowVisible(gGuiSettings)
        if !SaveSettings(true)
            return

    activeCount := 0
    for check in gChecks
        if check.Enabled
            activeCount++
    if (activeCount = 0) {
        MsgBox("Включите хотя бы одну проверку в настройках.")
        return
    }

    gameWindow := WinExist("ahk_exe noita.exe")
    if !gameWindow {
        MsgBox("Запустите Noita перед началом проверки.")
        return
    }

    if IsSet(gGuiSettings)
        gGuiSettings.Hide()
    WinMinimize("ahk_id " . gGuiMain.Hwnd)
    WinActivate("ahk_id " . gameWindow)
    if !WinWaitActive("ahk_id " . gameWindow, , 2) {
        WinRestore("ahk_id " . gGuiMain.Hwnd)
        MsgBox("Не удалось переключиться на окно Noita.")
        return
    }

    gIsBotRunning := true
    UpdateStatus("Работает (Start: " . gStartHotkey . ", Stop: " . gStopHotkey . ")")
    completed := false

    Loop {
        if !gIsBotRunning
            break

        ; 1. ждём чёрный экран загрузки
        while (GetPixelRGB(loadX, loadY) = loadColor) {
            if !WaitOrStop(50)
                break 2
        }

        if !gIsBotRunning
            break

        ; 2. небольшая задержка после исчезновения чёрного
        if !WaitOrStop(500)
            break

        ; 3. открываем инвентарь
        Send("{" . InvKey . "}")
        if !WaitOrStop(300)
            break

        ; 4. проверяем все точки
        if AllChecksPass() {
            Send("{" . InvKey . "}")
            WaitOrStop(200)
            gIsBotRunning := false
            completed := true
            WinRestore("ahk_id " . gGuiMain.Hwnd)
            UpdateStatus("Условия выполнены")
            MsgBox("Все условия выполнены. Скрипт остановлен.")
            break
        }

        ; 5. закрываем инвентарь и рестартуем
        Send("{" . InvKey . "}")
        if !WaitOrStop(200)
            break

        if !RestartRun()
            break
        if !WaitOrStop(1000)
            break
    }

    if !completed {
        WinRestore("ahk_id " . gGuiMain.Hwnd)
        UpdateStatus("Остановлен")
    }
}

StopBot() {
    global gIsBotRunning
    gIsBotRunning := false
    UpdateStatus("Остановлен")
}

RestartRun() {
    global btn1, btn2, btn3

    Send("{Esc}")
    if !WaitOrStop(250)
        return false

    MouseClick("left", btn1[1], btn1[2])
    if !WaitOrStop(300)
        return false

    MouseClick("left", btn2[1], btn2[2])
    if !WaitOrStop(300)
        return false

    MouseClick("left", btn3[1], btn3[2])
    return WaitOrStop(300)
}

AllChecksPass() {
    global gChecks

    activeFound := false
    resultSet := false
    res := true

    for check in gChecks {
        if !check.Enabled
            continue

        activeFound := true
        col := GetPixelRGB(check.X, check.Y)
        ok := (col = check.ColorInt)

        if !resultSet {
            res := ok
            resultSet := true
        } else {
            op := NormalizeOp(check.Op)
            if (op = "OR")
                res := res || ok
            else
                res := res && ok
        }
    }

    if !activeFound
        return false

    return res
}

IsWindowVisible(guiObj) {
    try return DllCall("IsWindowVisible", "ptr", guiObj.Hwnd, "int")
    catch
        return false
}

WaitOrStop(ms) {
    global gIsBotRunning
    step := 30
    elapsed := 0
    while (elapsed < ms) {
        if !gIsBotRunning
            return false
        sleepDur := (ms - elapsed > step) ? step : (ms - elapsed)
        Sleep(sleepDur)
        elapsed += sleepDur
    }
    return gIsBotRunning
}

LoadConfigFromFile() {
    global gConfigFile, gStartHotkey, gStopHotkey, InvKey, loadX, loadY, loadColor
        , btn1, btn2, btn3, gChecks, MAX_CHECKS

    if !FileExist(gConfigFile)
        return

    try {
        gStartHotkey := IniRead(gConfigFile, "General", "StartHotkey", gStartHotkey)
        gStopHotkey  := IniRead(gConfigFile, "General", "StopHotkey", gStopHotkey)
        InvKey       := IniRead(gConfigFile, "General", "InvKey", InvKey)
        loadX        := ParseIntSafe(IniRead(gConfigFile, "General", "LoadX", loadX), loadX)
        loadY        := ParseIntSafe(IniRead(gConfigFile, "General", "LoadY", loadY), loadY)
        loadColorStr := IniRead(gConfigFile, "General", "LoadColor", Format("0x{:06X}", loadColor & 0xFFFFFF))
        loadColor    := ColorStringToInt(loadColorStr, loadColor)

        btn1[1] := ParseIntSafe(IniRead(gConfigFile, "Buttons", "Btn1X", btn1[1]), btn1[1])
        btn1[2] := ParseIntSafe(IniRead(gConfigFile, "Buttons", "Btn1Y", btn1[2]), btn1[2])
        btn2[1] := ParseIntSafe(IniRead(gConfigFile, "Buttons", "Btn2X", btn2[1]), btn2[1])
        btn2[2] := ParseIntSafe(IniRead(gConfigFile, "Buttons", "Btn2Y", btn2[2]), btn2[2])
        btn3[1] := ParseIntSafe(IniRead(gConfigFile, "Buttons", "Btn3X", btn3[1]), btn3[1])
        btn3[2] := ParseIntSafe(IniRead(gConfigFile, "Buttons", "Btn3Y", btn3[2]), btn3[2])

        gChecks := []
        cnt := ParseIntSafe(IniRead(gConfigFile, "Checks", "Count", 0), 0)
        if (cnt > MAX_CHECKS)
            cnt := MAX_CHECKS

        Loop cnt {
            idx := A_Index
            sec := "Check" . idx
            name := IniRead(gConfigFile, sec, "Name", "")
            xVal := IniRead(gConfigFile, sec, "X", "")
            yVal := IniRead(gConfigFile, sec, "Y", "")
            col  := IniRead(gConfigFile, sec, "Color", "")
            en   := ParseIntSafe(IniRead(gConfigFile, sec, "Enabled", 1), 1)
            opVal:= NormalizeOp(IniRead(gConfigFile, sec, "Op", "AND"))
            if (name = "" && xVal = "" && yVal = "")
                continue
            x := ParseIntSafe(xVal, "")
            y := ParseIntSafe(yVal, "")
            if (x = "" || y = "")
                continue
            check := {
                Enabled:  en ? true : false,
                Name:     name,
                X:        x,
                Y:        y,
                ColorInt: ColorStringToInt(col, 0x000000),
                Op:       opVal
            }
            gChecks.Push(check)
        }
    } catch {
        ; если не удалось прочитать, просто оставим значения по умолчанию
    }
}

SaveConfigToFile() {
    global gConfigFile, gStartHotkey, gStopHotkey, InvKey, loadX, loadY, loadColor
        , btn1, btn2, btn3, gChecks

    IniWrite(gStartHotkey, gConfigFile, "General", "StartHotkey")
    IniWrite(gStopHotkey,  gConfigFile, "General", "StopHotkey")
    IniWrite(InvKey,       gConfigFile, "General", "InvKey")
    IniWrite(loadX,        gConfigFile, "General", "LoadX")
    IniWrite(loadY,        gConfigFile, "General", "LoadY")
    IniWrite(Format("0x{:06X}", loadColor & 0xFFFFFF), gConfigFile, "General", "LoadColor")

    IniWrite(btn1[1], gConfigFile, "Buttons", "Btn1X")
    IniWrite(btn1[2], gConfigFile, "Buttons", "Btn1Y")
    IniWrite(btn2[1], gConfigFile, "Buttons", "Btn2X")
    IniWrite(btn2[2], gConfigFile, "Buttons", "Btn2Y")
    IniWrite(btn3[1], gConfigFile, "Buttons", "Btn3X")
    IniWrite(btn3[2], gConfigFile, "Buttons", "Btn3Y")

    IniWrite(gChecks.Length, gConfigFile, "Checks", "Count")

    idx := 0
    for check in gChecks {
        idx++
        sec := "Check" . idx
        IniWrite(check.Enabled ? 1 : 0, gConfigFile, sec, "Enabled")
        IniWrite(check.Name, gConfigFile, sec, "Name")
        IniWrite(check.X, gConfigFile, sec, "X")
        IniWrite(check.Y, gConfigFile, sec, "Y")
        IniWrite(Format("0x{:06X}", check.ColorInt & 0xFFFFFF), gConfigFile, sec, "Color")
        IniWrite(NormalizeOp(check.HasOwnProp("Op") ? check.Op : "AND"), gConfigFile, sec, "Op")
    }
}

; ==========================
; КАСТОМНЫЙ ПОИСК ПИКСЕЛЯ
; ==========================

StartPick(kind, idx := 0) {
    global gPickTarget
    gPickTarget.Kind := kind
    gPickTarget.Index := idx
    ToolTip("Наведи мышь на нужный пиксель и нажми Ctrl+Alt+P")
}

CapturePixel() {
    global gPickTarget, gCheckCtrls, gGuiSettings

    if (gPickTarget.Kind = "")
        return

    MouseGetPos(&mx, &my)
    col := GetPixelRGB(mx, my)

    switch gPickTarget.Kind {
        case "check":
            if (gPickTarget.Index = 0 || gPickTarget.Index > gCheckCtrls.Length)
                return ResetPick()
            row := gCheckCtrls[gPickTarget.Index]
            row.XCtrl.Value     := mx
            row.YCtrl.Value     := my
            row.ColorCtrl.Value := Format("0x{:06X}", col & 0xFFFFFF)
        case "load":
            try {
                gGuiSettings["LoadXEdit"].Value := mx
                gGuiSettings["LoadYEdit"].Value := my
                gGuiSettings["LoadColorEdit"].Value := Format("0x{:06X}", col & 0xFFFFFF)
            }
        case "btn1":
            try {
                gGuiSettings["Btn1X"].Value := mx
                gGuiSettings["Btn1Y"].Value := my
            }
        case "btn2":
            try {
                gGuiSettings["Btn2X"].Value := mx
                gGuiSettings["Btn2Y"].Value := my
            }
        case "btn3":
            try {
                gGuiSettings["Btn3X"].Value := mx
                gGuiSettings["Btn3Y"].Value := my
            }
    }

    ResetPick()
}

ResetPick() {
    global gPickTarget
    gPickTarget := {Kind: "", Index: 0}
    ToolTip("")
}
