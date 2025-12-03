#Requires AutoHotkey v2.0

; ==========================
; ГЛОБАЛЬНЫЕ НАСТРОЙКИ ПО УМОЛЧАНИЮ
; ==========================

global loadX  := 50
global loadY  := 500
global loadColor := 0x000000     ; цвет пикселя загрузки (чёрный экран)

global btn1 := [957, 728]        ; координаты трёх кнопок меню (как в твоём старом скрипте)
global btn2 := [674, 217]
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
global gOpGap := 24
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

    gGuiMain := Gui("+AlwaysOnTop", "Noita Wand Checker")

    gGuiMain.Add("Text", "xm ym", "Горячие клавиши:")
    gGuiMain.Add("Text", "xm y+5 w70", "Start:")
    gGuiMain.Add("Edit", "vStartKey w80", gStartHotkey)
    gGuiMain.Add("Text", "x+10 w70", "Stop:")
    gGuiMain.Add("Edit", "vStopKey w80", gStopHotkey)

    gGuiMain.Add("Text", "xm y+10 w260", "Захват пикселя: Ctrl+Alt+P")

    gGuiMain.Add("Text", "xm y+15 w260 vStatusText", "Статус: Ожидание")

    btnW := 95
    btnSettings := gGuiMain.Add("Button", "xm y+15 w" . btnW, "Настройки...")
    btnStart    := gGuiMain.Add("Button", "x+10 w" . btnW,    "Start")
    btnStop     := gGuiMain.Add("Button", "x+10 w" . btnW,    "Stop")
    btnExit     := gGuiMain.Add("Button", "x+10 w" . btnW,    "Выход")

    btnSettings.OnEvent("Click", ShowSettingsGui)
    btnStart.OnEvent("Click", StartFromGui)
    btnStop.OnEvent("Click", (*) => StopBot())
    btnExit.OnEvent("Click", (*) => ExitApp())

    gGuiMain.OnEvent("Close", (*) => ExitApp())

    gGuiMain.Show()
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

    BindHotkeys(startKey, stopKey)
    StartBot()
}

; ==========================
; ПРИВЯЗКА ГОРЯЧИХ КЛАВИШ
; ==========================

BindHotkeys(startKey, stopKey) {
    global gStartHotkey, gStopHotkey
    static prevStart := ""
    static prevStop  := ""

    if (prevStart != "")
        Hotkey(prevStart, "Off")
    if (prevStop != "")
        Hotkey(prevStop, "Off")

    Hotkey(startKey, StartHotkeyHandler, "On")
    Hotkey(stopKey,  StopHotkeyHandler,  "On")

    prevStart     := startKey
    prevStop      := stopKey
    gStartHotkey  := startKey
    gStopHotkey   := stopKey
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

    if !IsSet(gGuiSettings) {
        CreateSettingsGui()
    }
    FillSettingsFromConfig()
    gGuiSettings.Show()
}

CreateSettingsGui() {
    global gGuiSettings, gCheckCtrls, gRowStartY, gRowHeight
    global gColEnabled, gColName, gColX, gColY, gColColor, gColBtn
    global gGuiMain

    gGuiSettings := Gui("+Owner" . gGuiMain.Hwnd . " +AlwaysOnTop", "Настройки проверок")
    gGuiSettings.MarginX := 12
    gGuiSettings.MarginY := 12

    margin := 12
    groupW := 640
    gRowHeight := 36

    currentY := margin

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
    currentY += 130 + 12
    checksTop := currentY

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
    gGuiSettings.Add("GroupBox", Format("x{} y{} w{} h580", margin, checksTop, groupW), "Проверки пикселей")
    gGuiSettings.Add("Text", Format("x{} y{} w24 Center", gColDrag, headerY), "<>")
    gGuiSettings.Add("Text", Format("x{} y{} w30 Center", gColEnabled, headerY), "Вкл")
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", gColOp, headerY), "И/ИЛИ")
    gGuiSettings.Add("Text", Format("x{} y{} w160", gColName, headerY), "Имя")
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", gColX, headerY), "X")
    gGuiSettings.Add("Text", Format("x{} y{} w60 Center", gColY, headerY), "Y")
    gGuiSettings.Add("Text", Format("x{} y{} w80 Center", gColColor, headerY), "Цвет")
    gGuiSettings.Add("Text", Format("x{} y{} w70 Center", gColBtn, headerY), "Пиксель")

    gCheckCtrls := []   ; очищаем

    gRowStartY := headerY + 36
    btnY := gRowStartY + MAX_CHECKS * (gRowHeight + gOpGap) + 20

    btnAdd := gGuiSettings.Add("Button", Format("x{} y{} w130", margin + 8, btnY), "Добавить точку")
    btnAdd.OnEvent("Click", AddCheckRowFromButton)

    btnSave := gGuiSettings.Add("Button", Format("x{} y{} w120", margin + 170, btnY), "Сохранить")
    btnClose := gGuiSettings.Add("Button", Format("x{} y{} w120", margin + 310, btnY), "Закрыть")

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

    ; удаляем старые строки проверок
    for row in gCheckCtrls {
        if row.HasOwnProp("DragCtrl")
            row.DragCtrl.Destroy()
        if row.HasOwnProp("EnabledCtrl")
            row.EnabledCtrl.Destroy()
        if row.HasOwnProp("OpCtrl")
            row.OpCtrl.Destroy()
        if row.HasOwnProp("NameCtrl")
            row.NameCtrl.Destroy()
        if row.HasOwnProp("XCtrl")
            row.XCtrl.Destroy()
        if row.HasOwnProp("YCtrl")
            row.YCtrl.Destroy()
        if row.HasOwnProp("ColorCtrl")
            row.ColorCtrl.Destroy()
        if row.HasOwnProp("PixelBtn")
            row.PixelBtn.Destroy()
    }
    gCheckCtrls := []

    ; пересоздаём строки по текущему gChecks
    if (gChecks.Length = 0) {
        ; создадим хотя бы одну строку по умолчанию
        AddCheckRow("Посох 1 (энерг. сфера)")
        AddCheckRow("Посох 2 (динамит)")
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
    yPos := gRowStartY + (idx - 1) * (gRowHeight + gOpGap)
    opY := yPos - Floor(gOpGap / 2)

    row := {}

    baseY := yPos + 10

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

    RefreshOpControls()
}

SaveSettingsFromGui(*) {
    global gGuiSettings, InvKey, loadX, loadY, loadColor
        , btn1, btn2, btn3, gChecks, gCheckCtrls

    if !IsSet(gGuiSettings)
        return

    gGuiSettings.Submit(false)

    InvKey    := gGuiSettings["InvKeyEdit"].Value
    loadX     := ParseIntSafe(gGuiSettings["LoadXEdit"].Value, loadX)
    loadY     := ParseIntSafe(gGuiSettings["LoadYEdit"].Value, loadY)
    loadColor := ColorStringToInt(gGuiSettings["LoadColorEdit"].Value, loadColor)

    btn1[1] := ParseIntSafe(gGuiSettings["Btn1X"].Value, btn1[1])
    btn1[2] := ParseIntSafe(gGuiSettings["Btn1Y"].Value, btn1[2])
    btn2[1] := ParseIntSafe(gGuiSettings["Btn2X"].Value, btn2[1])
    btn2[2] := ParseIntSafe(gGuiSettings["Btn2Y"].Value, btn2[2])
    btn3[1] := ParseIntSafe(gGuiSettings["Btn3X"].Value, btn3[1])
    btn3[2] := ParseIntSafe(gGuiSettings["Btn3Y"].Value, btn3[2])

    gChecks := []

    idx := 0
    for row in gCheckCtrls {
        idx++
        name  := Trim(row.NameCtrl.Value)
        xStr  := Trim(row.XCtrl.Value)
        yStr  := Trim(row.YCtrl.Value)
        colStr:= Trim(row.ColorCtrl.Value)
        en    := row.EnabledCtrl.Value

        if (name = "" && xStr = "" && yStr = "")
            continue  ; пустая строка нам не нужна

        if (xStr = "" || yStr = "" || colStr = "") {
            MsgBox(Format('У точки "{1}" не заданы X/Y/Цвет - она будет пропущена.', name))
            continue
        }

        x := ParseIntSafe(xStr, "")
        y := ParseIntSafe(yStr, "")
        if (x = "" || y = "") {
            MsgBox(Format('У точки "{1}" некорректные координаты ("{2}", "{3}") - пропущена.', name, xStr, yStr))
            continue
        }

        check := {
            Enabled:  en ? true : false,
            Name:     name,
            X:        x,
            Y:        y,
            ColorInt: ColorStringToInt(colStr),
            Op:       idx = 1 ? "AND" : OpFromDisplay(row.OpCtrl.Text)
        }
        gChecks.Push(check)
    }

    SaveConfigToFile()
    MsgBox("Настройки сохранены. Точек: " . gChecks.Length)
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
    global gIsBotRunning, gChecks, gGuiSettings, gStartHotkey, gStopHotkey
    global InvKey, loadX, loadY, loadColor

    if (gIsBotRunning)
        return

    ; на всякий случай сохраняем настройки, если окно настроек открыто
    if IsSet(gGuiSettings) && IsWindowVisible(gGuiSettings)
        SaveSettingsFromGui()

    if (gChecks.Length = 0) {
        MsgBox("Нет ни одной активной проверки. Зайди в Настройки и добавь точки.")
        return
    }

    gIsBotRunning := true
    UpdateStatus("Работает (Start: " . gStartHotkey . ", Stop: " . gStopHotkey . ")")

    MsgBox("Скрипт запущен." . "`nСтоп: " . gStopHotkey)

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
            MsgBox("Все условия выполнены. Скрипт остановлен.")
            gIsBotRunning := false
            break
        }

        ; 5. закрываем инвентарь и рестартуем
        Send("{" . InvKey . "}")
        if !WaitOrStop(200)
            break

        RestartRun()
        if !WaitOrStop(1000)
            break
    }

    UpdateStatus("Остановлен")
}

StopBot() {
    global gIsBotRunning
    gIsBotRunning := false
    UpdateStatus("Остановлен")
}

RestartRun() {
    global btn1, btn2, btn3

    Send("{Esc}")
    WaitOrStop(250)

    MouseClick("left", btn1[1], btn1[2])
    WaitOrStop(300)

    MouseClick("left", btn2[1], btn2[2])
    WaitOrStop(300)

    MouseClick("left", btn3[1], btn3[2])
    WaitOrStop(300)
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
        return true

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
