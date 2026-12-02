#Requires AutoHotkey v2.0
#SingleInstance Ignore

global gConfigFile := A_ScriptDir "\noita_reload.ini"
global gConfig := LoadConfig(gConfigFile)
global gMain := 0, gSettings := 0, gDraft := 0
global gGroupIndex := 0, gCheckIndex := 0
global gTargetOptions := [], gPick := 0, gRun := 0

CoordMode("Pixel", "Screen")
CoordMode("Mouse", "Screen")

CreateMain()
if !BindHotkeys(gConfig.StartKey, gConfig.StopKey) {
    gConfig.StartKey := "F6"
    gConfig.StopKey := "F7"
    BindHotkeys(gConfig.StartKey, gConfig.StopKey)
}
RefreshMainTarget()

^!p::CapturePoint()

CreateMain() {
    global gMain
    gMain := NewWindow("+AlwaysOnTop", "Noita Reload")
    Heading(gMain, "x24 y16 w472 h36", "Noita Reload", 20)
    gMain.AddText("x24 y64 w472 h20", "Что ролить")
    gMain.AddDropDownList("x24 y88 w472 r12 vTarget").OnEvent("Change", SelectTarget)
    gMain.AddText("x24 y124 w472 h40 c635D53 vTargetNote")

    gMain.AddButton("x24 y172 w164 h36 Default vStart", "Запустить ролл").OnEvent("Click", StartRoll)
    gMain.AddButton("x196 y172 w124 h36 vStop Disabled", "Остановить").OnEvent("Click", StopRoll)
    gMain.AddText("x332 y172 w164 h36 Right +0x200 c635D53 vKeys")

    gMain.AddText("x24 y228 w472 h24 c71501E vStatus", "Готов к запуску")
    gMain.AddText("x24 y252 w472 h44 c635D53 vResult", "Начинайте из забега с закрытым инвентарём")
    gMain.AddButton("x24 y308 w152 h32 vRules", "Условия ролла").OnEvent("Click", (*) => OpenSettings(1))
    gMain.AddButton("x184 y308 w176 h32 vGeneral", "Основные настройки").OnEvent("Click", (*) => OpenSettings(2))
    gMain.OnEvent("Close", (*) => ExitApp())
    gMain.Show("w520 h364")
}

NewWindow(options, title) {
    guiObj := Gui(options, title)
    guiObj.BackColor := "F6F4EF"
    guiObj.SetFont("s10 c26231E", "Segoe UI")
    return guiObj
}

Heading(guiObj, options, text, size := 12) {
    guiObj.SetFont("s" size " w600 c26231E")
    guiObj.AddText(options, text)
    guiObj.SetFont("s10 w400 c26231E")
}

RefreshMainTarget() {
    global gMain, gConfig, gTargetOptions
    gTargetOptions := [0]
    labels := ["Любой вариант с галочкой"]
    nameCounts := Map()
    nameCounts.CaseSense := false
    for group in gConfig.Groups
        if EnabledChecks(group)
            nameCounts[group.Name] := nameCounts.Get(group.Name, 0) + 1
    for index, group in gConfig.Groups {
        if EnabledChecks(group) {
            gTargetOptions.Push(index)
            labels.Push(nameCounts[group.Name] > 1 ? group.Name " · " index : group.Name)
        }
    }
    selected := 1
    for optionIndex, groupIndex in gTargetOptions
        if groupIndex = gConfig.Target
            selected := optionIndex
    gConfig.Target := gTargetOptions[selected]
    gMain["Target"].Delete()
    gMain["Target"].Add(labels)
    gMain["Target"].Choose(selected)
    gMain["Keys"].Text := gConfig.StartKey " / " gConfig.StopKey
    RefreshTargetNote()
}

SelectTarget(*) {
    global gConfig, gTargetOptions, gMain
    gConfig.Target := gTargetOptions[gMain["Target"].Value]
    RefreshTargetNote()
}

RefreshTargetNote() {
    global gMain, gConfig, gTargetOptions
    if gTargetOptions.Length = 1 {
        note := "Добавьте вариант и включите хотя бы одно условие"
    } else if gConfig.Target {
        count := EnabledChecks(gConfig.Groups[gConfig.Target])
        note := "Стоп при совпадении всех включённых условий варианта (" count ")"
    } else {
        count := 0
        for group in gConfig.Groups
            if group.Enabled && EnabledChecks(group)
                count += 1
        note := count ? "Стоп при первом совпадении · вариантов в поиске: " count
            : "Выберите цель из списка или отметьте варианты в условиях ролла"
    }
    gMain["TargetNote"].Text := note
}

OpenSettings(tab) {
    global gSettings, gDraft, gConfig, gMain, gRun
    if gRun
        return
    if gSettings {
        gSettings["Tab"].Choose(tab)
        gSettings.Show()
        return
    }
    gDraft := CopyConfig(gConfig)
    gSettings := NewWindow("+Owner" gMain.Hwnd, "Настройки Noita Reload")
    tabs := gSettings.AddTab3("x16 y16 w800 h512 vTab", ["Условия ролла", "Основные"])
    tabs.UseTab(1)
    CreateRulesTab()
    tabs.UseTab(2)
    CreateGeneralTab()
    tabs.UseTab()
    gSettings.AddText("x24 y548 w484 h24 +0x200 c635D53 vSettingsNote", "Захват с экрана — Ctrl+Alt+P")
    gSettings.AddButton("x532 y544 w128 h32", "Отмена").OnEvent("Click", CloseSettings)
    gSettings.AddButton("x668 y544 w140 h32 Default", "Сохранить").OnEvent("Click", SaveAndCloseSettings)
    gSettings.OnEvent("Close", CloseSettings)
    gSettings.OnEvent("Escape", CloseSettings)
    RenderGroups(gDraft.Target)
    tabs.Choose(tab)
    gSettings.Show("w832 h592")
}

CreateRulesTab() {
    global gSettings
    Heading(gSettings, "x36 y56 w248 h24", "Варианты через ИЛИ")
    gSettings.AddText("x36 y84 w760 h24 c635D53", "Любой вариант подходит, если в нём совпали все условия с галочкой")
    groups := gSettings.AddListView("x36 y116 w248 h288 Checked -Multi NoSortHdr vGroups", ["Что ролить", "Усл."])
    groups.ModifyCol(1, 174)
    groups.ModifyCol(2, "48 Right")
    groups.OnEvent("ItemFocus", SelectGroup)
    groups.OnEvent("ItemCheck", ToggleGroup)
    gSettings.AddButton("x36 y412 w248 h32", "Добавить вариант").OnEvent("Click", AddGroup)
    gSettings.AddButton("x36 y452 w120 h32 vCopyGroup", "Дублировать").OnEvent("Click", CopyGroup)
    gSettings.AddButton("x164 y452 w120 h32 vRemoveGroup", "Удалить").OnEvent("Click", RemoveGroup)
    gSettings.AddText("x36 y492 w248 h24 c635D53", "Галочка добавляет вариант в ИЛИ")

    gSettings.AddText("x304 y116 w492 h20", "Название варианта")
    gSettings.AddEdit("x304 y140 w492 h28 vGroupName").OnEvent("Change", RenameGroup)
    Heading(gSettings, "x304 y184 w492 h24", "Условия через И")
    checks := gSettings.AddListView("x304 y212 w492 h144 Checked -Multi NoSortHdr vChecks", ["Условие", "Цвет", "X", "Y"])
    checks.ModifyCol(1, 244)
    checks.ModifyCol(2, 112)
    checks.ModifyCol(3, "54 Right")
    checks.ModifyCol(4, "54 Right")
    checks.OnEvent("ItemFocus", SelectCheck)
    checks.OnEvent("ItemCheck", ToggleCheck)

    gSettings.AddButton("x304 y364 w172 h32 vAddCheck", "Добавить условие").OnEvent("Click", AddCheck)
    gSettings.AddButton("x484 y364 w100 h32 vRemoveCheck", "Удалить").OnEvent("Click", RemoveCheck)
    gSettings.AddText("x304 y412 w492 h20", "Что проверяем в инвентаре")
    gSettings.AddEdit("x304 y436 w492 h28 vCheckName").OnEvent("Change", EditCheck)
    for field in [["Сравнение", "x304 w144"], ["Цвет RGB", "x456 w92"], ["X", "x556 w52"], ["Y", "x616 w52"]]
        gSettings.AddText(field[2] " y472 h20 c635D53", field[1])
    gSettings.AddDropDownList("x304 y496 w144 vCompare Choose1", ["Цвет совпадает", "Цвет отличается"]).OnEvent("Change", EditCheck)
    gSettings.AddEdit("x456 y496 w92 h24 vCheckColor").OnEvent("Change", EditCheck)
    gSettings.AddEdit("x556 y496 w52 h24 Right vCheckX").OnEvent("Change", EditCheck)
    gSettings.AddEdit("x616 y496 w52 h24 Right vCheckY").OnEvent("Change", EditCheck)
    gSettings.AddButton("x676 y492 w120 h28 vPickCheck", "Снять пиксель").OnEvent("Click", (*) => BeginPick("check"))
}

CreateGeneralTab() {
    global gSettings, gDraft
    Heading(gSettings, "x36 y56 w760 h24", "Клавиши")
    for index, item in [["StartKey", "Запуск ролла"], ["StopKey", "Остановка ролла"], ["InvKey", "Инвентарь в Noita"]] {
        x := 36 + (index - 1) * 216
        gSettings.AddText("x" x " y88 w196 h20", item[2])
        gSettings.AddEdit("x" x " y112 w192 h28 v" item[1], gDraft.%item[1]%)
    }
    gSettings.AddText("x36 y148 w760 h20 c635D53", "Инвентарь должен открываться и закрываться одной клавишей, например Tab")

    Heading(gSettings, "x36 y184 w760 h24", "Ожидание загрузки")
    gSettings.AddText("x36 y212 w760 h36 c635D53", "Снимите пиксель с экрана загрузки. Пока его цвет совпадает, скрипт ждёт и не открывает инвентарь.")
    AddPointHeaders(244, true)
    AddGeneralPoint(268, "Пиксель загрузки", "load", gDraft.Load, true)

    Heading(gSettings, "x36 y316 w760 h24", "Клики для нового забега")
    gSettings.AddText("x36 y344 w760 h20 c635D53", "При несовпадении скрипт нажимает Esc и кликает по трём точкам сверху вниз")
    AddPointHeaders(372)
    for index, caption in ["1. «Новая игра» в меню паузы", "2. Запуск выбранного режима", "3. Подтверждение «Да»"]
        AddGeneralPoint(396 + (index - 1) * 40, caption, "Click" index, gDraft.Clicks[index])
}

AddPointHeaders(y, withColor := false) {
    global gSettings
    gSettings.AddText("x380 y" y " w72 h20 c635D53", "X")
    gSettings.AddText("x460 y" y " w72 h20 c635D53", "Y")
    if withColor
        gSettings.AddText("x540 y" y " w108 h20 c635D53", "Цвет RGB")
}

AddGeneralPoint(y, caption, key, point, withColor := false) {
    global gSettings
    gSettings.AddText("x36 y" y " w332 h28 +0x200", caption)
    gSettings.AddEdit("x380 y" y " w72 h28 Right v" key "X", point.X)
    gSettings.AddEdit("x460 y" y " w72 h28 Right v" key "Y", point.Y)
    if withColor
        gSettings.AddEdit("x540 y" y " w108 h28 v" key "Color", FormatColor(point.Color))
    buttonText := withColor ? "Снять пиксель" : "Снять точку"
    gSettings.AddButton("x656 y" y " w140 h28", buttonText).OnEvent("Click", (*) => BeginPick(key))
}

RenderGroups(wanted := 0) {
    global gSettings, gDraft, gGroupIndex
    list := gSettings["Groups"]
    gGroupIndex := 0
    list.Delete()
    for group in gDraft.Groups
        list.Add(group.Enabled ? "Check" : "", DisplayGroup(group), EnabledChecks(group))
    if list.GetCount() {
        wanted := Max(1, Min(wanted, list.GetCount()))
        list.Modify(wanted, "Select Focus Vis")
    }
    SelectGroup(list, wanted)
}

DisplayGroup(group) {
    return Trim(group.Name) = "" ? "Без названия" : group.Name
}

SelectGroup(ctrl, row) {
    global gSettings, gDraft, gGroupIndex
    if row < 1 || row > gDraft.Groups.Length
        row := 0
    gGroupIndex := row
    gSettings["GroupName"].Value := row ? gDraft.Groups[row].Name : ""
    for name in ["GroupName", "CopyGroup", "RemoveGroup", "Checks", "AddCheck"]
        gSettings[name].Enabled := !!row
    RenderChecks()
}

ToggleGroup(ctrl, row, checked) {
    global gDraft
    if row >= 1 && row <= gDraft.Groups.Length
        gDraft.Groups[row].Enabled := checked
}

RenameGroup(ctrl, *) {
    global gDraft, gGroupIndex, gSettings
    if !gGroupIndex
        return
    group := gDraft.Groups[gGroupIndex]
    group.Name := ctrl.Value
    gSettings["Groups"].Modify(gGroupIndex, "Col1", DisplayGroup(group))
}

AddGroup(*) {
    global gDraft, gSettings
    gDraft.Groups.Push(NewGroup("Вариант " (gDraft.Groups.Length + 1)))
    RenderGroups(gDraft.Groups.Length)
    gSettings["GroupName"].Focus()
}

CopyGroup(*) {
    global gDraft, gGroupIndex, gSettings
    group := CopyGroupData(gDraft.Groups[gGroupIndex])
    group.Name .= " (копия)"
    gDraft.Groups.Push(group)
    RenderGroups(gDraft.Groups.Length)
    gSettings["GroupName"].Focus()
}

RemoveGroup(*) {
    global gDraft, gGroupIndex
    removed := gGroupIndex
    gDraft.Groups.RemoveAt(removed)
    if gDraft.Target = removed
        gDraft.Target := 0
    else if gDraft.Target > removed
        gDraft.Target -= 1
    RenderGroups(removed)
}

RenderChecks(wanted := 0) {
    global gSettings, gDraft, gGroupIndex, gCheckIndex
    list := gSettings["Checks"]
    gCheckIndex := 0
    list.Delete()
    if gGroupIndex {
        for check in gDraft.Groups[gGroupIndex].Checks
            list.Add(check.Enabled ? "Check" : "", CheckColumns(check)*)
    }
    if list.GetCount() {
        wanted := Max(1, Min(wanted, list.GetCount()))
        list.Modify(wanted, "Select Focus Vis")
    }
    SelectCheck(list, wanted)
}

CheckColumns(check) {
    name := Trim(check.Name) = "" ? "Без названия" : check.Name
    comparator := check.Compare = "NE" ? "≠ " : "= "
    return [name, comparator check.Color, check.X, check.Y]
}

SelectCheck(ctrl, row) {
    global gSettings, gDraft, gGroupIndex, gCheckIndex
    gCheckIndex := gGroupIndex && row >= 1 && row <= gDraft.Groups[gGroupIndex].Checks.Length ? row : 0
    check := gCheckIndex ? gDraft.Groups[gGroupIndex].Checks[gCheckIndex] : NewCheck()
    gSettings["CheckName"].Value := check.Name
    gSettings["CheckColor"].Value := check.Color
    gSettings["CheckX"].Value := check.X
    gSettings["CheckY"].Value := check.Y
    gSettings["Compare"].Choose(check.Compare = "NE" ? 2 : 1)
    for name in ["CheckName", "CheckColor", "CheckX", "CheckY", "Compare", "PickCheck", "RemoveCheck"]
        gSettings[name].Enabled := !!gCheckIndex
}

ToggleCheck(ctrl, row, checked) {
    global gDraft, gGroupIndex
    if !gGroupIndex
        return
    group := gDraft.Groups[gGroupIndex]
    if row >= 1 && row <= group.Checks.Length {
        group.Checks[row].Enabled := checked
        RefreshGroupCount()
    }
}

EditCheck(*) {
    global gSettings, gDraft, gGroupIndex, gCheckIndex
    if !gCheckIndex
        return
    check := gDraft.Groups[gGroupIndex].Checks[gCheckIndex]
    check.Name := gSettings["CheckName"].Value
    check.Color := gSettings["CheckColor"].Value
    check.X := gSettings["CheckX"].Value
    check.Y := gSettings["CheckY"].Value
    check.Compare := gSettings["Compare"].Value = 2 ? "NE" : "EQ"
    gSettings["Checks"].Modify(gCheckIndex, "", CheckColumns(check)*)
}

AddCheck(*) {
    global gDraft, gGroupIndex, gSettings
    checks := gDraft.Groups[gGroupIndex].Checks
    checks.Push(NewCheck())
    RenderChecks(checks.Length)
    RefreshGroupCount()
    gSettings["CheckName"].Focus()
}

RemoveCheck(*) {
    global gDraft, gGroupIndex, gCheckIndex
    removed := gCheckIndex
    gDraft.Groups[gGroupIndex].Checks.RemoveAt(removed)
    RenderChecks(removed)
    RefreshGroupCount()
}

RefreshGroupCount() {
    global gSettings, gDraft, gGroupIndex
    gSettings["Groups"].Modify(gGroupIndex, "Col2", EnabledChecks(gDraft.Groups[gGroupIndex]))
}

EnabledChecks(group) {
    count := 0
    for check in group.Checks
        count += !!check.Enabled
    return count
}

CloseSettings(*) {
    global gSettings, gDraft, gGroupIndex, gCheckIndex
    gSettings.Destroy()
    gSettings := 0
    gDraft := 0
    gGroupIndex := 0
    gCheckIndex := 0
}

SaveAndCloseSettings(*) {
    if SaveSettings()
        CloseSettings()
}

SaveSettings() {
    global gSettings, gConfig, gDraft, gConfigFile
    candidate := CopyConfig(gDraft)
    for key in ["StartKey", "StopKey", "InvKey"]
        candidate.%key% := Trim(gSettings[key].Value)
    if candidate.StartKey = ""
        return SettingsError("Укажите горячую клавишу запуска ролла.", 2, "StartKey")
    if candidate.StopKey = ""
        return SettingsError("Укажите горячую клавишу остановки ролла.", 2, "StopKey")
    if !GetKeyVK(candidate.InvKey) && !GetKeySC(candidate.InvKey)
        return SettingsError("Укажите клавишу инвентаря в Noita, например Tab.", 2, "InvKey")
    if !ReadPointFields("load", &candidateLoad)
        return SettingsError("Укажите целые X и Y для пикселя загрузки.", 2, "loadX")
    if !TryParseColor(gSettings["loadColor"].Value, &color)
        return SettingsError("Введите цвет загрузки в виде 0xRRGGBB, например 0x000000.", 2, "loadColor")
    candidateLoad.Color := color
    candidate.Load := candidateLoad
    for index in [1, 2, 3] {
        if !ReadPointFields("Click" index, &point)
            return SettingsError("Укажите целые X и Y для клика " index ".", 2, "Click" index "X")
        candidate.Clicks[index] := point
    }
    for groupIndex, group in candidate.Groups {
        group.Name := Trim(group.Name)
        if group.Name = ""
            return RuleError("Назовите вариант, чтобы его можно было выбрать на главном экране.", groupIndex)
        for checkIndex, check in group.Checks {
            check.Name := Trim(check.Name)
            if check.Name = ""
                return RuleError("Назовите условие, например «Ускорятиум в колбе».", groupIndex, checkIndex, "CheckName")
            if !TryParseInteger(check.X, &x) || !TryParseInteger(check.Y, &y)
                return RuleError("Укажите целые X и Y или снимите пиксель в инвентаре.", groupIndex, checkIndex, "CheckX")
            if !TryParseColor(check.Color, &color)
                return RuleError("Введите цвет условия в виде 0xRRGGBB.", groupIndex, checkIndex, "CheckColor")
            check.X := x
            check.Y := y
            check.Color := FormatColor(color)
        }
    }

    if !IsTargetAvailable(candidate, candidate.Target)
        candidate.Target := 0
    if !BindHotkeys(candidate.StartKey, candidate.StopKey)
        return false
    try SaveConfig(candidate, gConfigFile)
    catch as err {
        BindHotkeys(gConfig.StartKey, gConfig.StopKey)
        return SettingsError("Не удалось записать настройки.`n" err.Message)
    }
    gConfig := candidate
    RefreshMainTarget()
    return true
}

SettingsError(message, tab := 0, field := "") {
    global gSettings
    if tab
        gSettings["Tab"].Choose(tab)
    if field != ""
        gSettings[field].Focus()
    MsgBox(message, "Настройки Noita Reload", "Icon!")
    return false
}

RuleError(message, groupIndex, checkIndex := 0, field := "GroupName") {
    global gSettings
    gSettings["Tab"].Choose(1)
    gSettings["Groups"].Modify(groupIndex, "Select Focus Vis")
    SelectGroup(gSettings["Groups"], groupIndex)
    if checkIndex {
        gSettings["Checks"].Modify(checkIndex, "Select Focus Vis")
        SelectCheck(gSettings["Checks"], checkIndex)
    }
    return SettingsError(message, 1, field)
}

ReadPointFields(key, &point) {
    global gSettings
    if !TryParseInteger(gSettings[key "X"].Value, &x) || !TryParseInteger(gSettings[key "Y"].Value, &y)
        return false
    point := {X: x, Y: y}
    return true
}

BeginPick(kind) {
    global gPick, gMain, gSettings
    gPick := kind
    gSettings.Hide()
    gMain.Hide()
    target := kind = "check" ? "пиксель в открытом инвентаре"
        : kind = "load" ? "пиксель экрана загрузки" : "нужную кнопку меню"
    ToolTip("Наведите курсор на " target " и нажмите Ctrl+Alt+P`nCtrl+Alt+Esc — отменить захват")
}

#HotIf gPick
^!Esc::EndPick()
#HotIf

CapturePoint() {
    global gPick, gSettings
    if !gPick
        return
    try {
        MouseGetPos(&x, &y)
        if gPick = "check" || gPick = "load"
            color := FormatColor(ReadPixel(x, y))
        gSettings[gPick "X"].Value := x
        gSettings[gPick "Y"].Value := y
        if IsSet(color)
            gSettings[gPick "Color"].Value := color
        if gPick = "check"
            EditCheck()
        gSettings["SettingsNote"].Text := "Снято с экрана  ·  X " x "  /  Y " y
    } catch as err {
        EndPick()
        MsgBox("Не удалось снять пиксель.`n" err.Message, "Noita Reload", "Icon!")
    } finally {
        if gPick
            EndPick()
    }
}

EndPick() {
    global gPick, gSettings, gMain
    gPick := 0
    ToolTip()
    gMain.Show("NA")
    gSettings.Show()
}

BindHotkeys(startKey, stopKey) {
    static previousStart := "", previousStop := ""
    startId := HotkeyIdentity(startKey)
    stopId := HotkeyIdentity(stopKey)
    if startId = stopId || HasReservedHotkey(startId) || HasReservedHotkey(stopId) {
        MsgBox("Назначьте разные клавиши запуска и остановки. Ctrl+Alt+P и Ctrl+Alt+Esc заняты захватом.", "Noita Reload", "Icon!")
        return false
    }
    if previousStart != "" {
        Hotkey(previousStart, "Off")
        Hotkey(previousStop, "Off")
    }
    try {
        Hotkey(startKey, StartRoll, "On")
        Hotkey(stopKey, StopRoll, "On")
    } catch as err {
        try Hotkey(startKey, "Off")
        try Hotkey(stopKey, "Off")
        if previousStart != "" {
            Hotkey(previousStart, StartRoll, "On")
            Hotkey(previousStop, StopRoll, "On")
        }
        MsgBox("Не удалось назначить клавиши запуска и остановки.`n" err.Message, "Noita Reload", "Icon!")
        return false
    }
    previousStart := startKey
    previousStop := stopKey
    return true
}

HotkeyIdentity(key) {
    key := StrLower(RegExReplace(key, "^[~*$]+"))
    if RegExMatch(key, "^([!^+#]+)(.+)$", &match) {
        keyName := GetKeyName(match[2])
        modifiers := ""
        for modifier in ["^", "!", "+", "#"]
            if InStr(match[1], modifier)
                modifiers .= modifier
        return modifiers (keyName != "" ? StrLower(keyName) : match[2])
    }
    keyName := GetKeyName(key)
    return keyName != "" ? StrLower(keyName) : key
}

HasReservedHotkey(key) {
    return key = "^!p" || key = "^!escape"
}

StartRoll(*) {
    global gRun, gConfig, gSettings, gMain, gPick, gConfigFile
    if gRun || gPick
        return
    if gSettings
        return SettingsError("Сохраните или закройте настройки перед запуском ролла.")

    try groups := BuildRollGroups(gConfig)
    catch as err {
        MsgBox(err.Message, "Noita Reload", "Icon!")
        return
    }
    if !groups.Length {
        MsgBox("Выберите цель в списке или отметьте варианты с условиями для поиска через ИЛИ.", "Noita Reload", "Icon!")
        return
    }

    game := WinExist("ahk_exe noita.exe")
    if !game {
        MsgBox("Откройте Noita и войдите в забег перед запуском ролла.", "Noita Reload", "Icon!")
        return
    }
    try SaveConfig(gConfig, gConfigFile)
    catch as err {
        MsgBox("Не удалось записать настройки.`n" err.Message, "Noita Reload", "Icon!")
        return
    }

    run := {Window: "ahk_id " game, Stop: false, FocusLost: false, Attempts: 0, Inventory: false}
    gRun := run
    SetRunning(true)
    status := "Ролл остановлен"
    detail := ""
    try {
        WinMinimize("ahk_id " gMain.Hwnd)
        WinActivate(run.Window)
        if !WinWaitActive(run.Window, , 2)
            throw Error("Не удалось переключиться на окно Noita.")
        while CanContinue(run) {
            while CanContinue(run) && ReadPixel(gConfig.Load.X, gConfig.Load.Y) = gConfig.Load.Color
                Sleep(50)
            if !WaitDuringRoll(run, 500)
                break

            Send("{" gConfig.InvKey "}")
            run.Inventory := true
            if !WaitDuringRoll(run, 300)
                break

            run.Attempts += 1
            gMain["Status"].Text := "Ролл идёт · попытка " run.Attempts
            match := FindMatch(groups, ReadPixel)
            CloseInventory(run)
            if !CanContinue(run)
                break
            if match {
                status := "Подходящий забег найден"
                detail := match.Name " · попытка " run.Attempts
                break
            }
            if !WaitDuringRoll(run, 200) || !RestartGame(run, gConfig.Clicks)
                break
        }
        if run.FocusLost
            detail := "Noita потеряла фокус · проверено забегов: " run.Attempts
        else if detail = ""
            detail := "Проверено забегов: " run.Attempts
    } catch as err {
        status := "Ошибка ролла"
        detail := err.Message
    } finally {
        try CloseInventory(run)
        gRun := 0
        SetRunning(false)
        gMain["Status"].Text := status
        gMain["Result"].Text := detail
        WinRestore("ahk_id " gMain.Hwnd)
    }
}

SetRunning(running) {
    global gMain
    for control in ["Start", "Target", "Rules", "General"]
        gMain[control].Enabled := !running
    gMain["Stop"].Enabled := running
    if running {
        gMain["Status"].Text := "Ожидание Noita"
        gMain["Result"].Text := ""
    }
}

StopRoll(*) {
    global gRun, gMain
    if gRun {
        gRun.Stop := true
        gMain["Status"].Text := "Остановка ролла"
    }
}

CanContinue(run) {
    if run.Stop
        return false
    if WinActive(run.Window)
        return true
    run.FocusLost := true
    return false
}

WaitDuringRoll(run, ms) {
    deadline := A_TickCount + ms
    while CanContinue(run) {
        remaining := deadline - A_TickCount
        if remaining <= 0
            return true
        Sleep(Min(remaining, 30))
    }
    return false
}

CloseInventory(run) {
    global gConfig
    if run.Inventory && WinActive(run.Window) {
        Send("{" gConfig.InvKey "}")
        run.Inventory := false
    }
}

RestartGame(run, clicks) {
    Send("{Esc}")
    delay := 250
    for point in clicks {
        if !WaitDuringRoll(run, delay)
            return false
        MouseClick("left", point.X, point.Y)
        delay := 300
    }
    return WaitDuringRoll(run, 1300)
}

IsTargetAvailable(config, index) {
    return index >= 1 && index <= config.Groups.Length
        && EnabledChecks(config.Groups[index])
}

BuildRollGroups(config) {
    groups := []
    for index, group in config.Groups {
        if config.Target ? config.Target != index : !group.Enabled
            continue
        checks := []
        for check in group.Checks {
            if !check.Enabled
                continue
            if !TryParseInteger(check.X, &x) || !TryParseInteger(check.Y, &y) || !TryParseColor(check.Color, &color)
                throw Error("Проверьте условие «" check.Name "» в варианте «" group.Name "».")
            checks.Push({X: x, Y: y, Color: color, Compare: check.Compare})
        }
        if checks.Length
            groups.Push({Name: group.Name, Checks: checks})
    }
    return groups
}

FindMatch(groups, getPixel) {
    colors := Map()
    for group in groups {
        passed := true
        for check in group.Checks {
            key := check.X ":" check.Y
            if !colors.Has(key)
                colors[key] := getPixel.Call(check.X, check.Y)
            if (colors[key] = check.Color) != (check.Compare = "EQ") {
                passed := false
                break
            }
        }
        if passed && group.Checks.Length
            return group
    }
    return 0
}

ReadPixel(x, y) {
    return Integer(PixelGetColor(x, y))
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
    number := Integer(SubStr(value, 1, 2) = "0x" ? value : "0x" value)
    return true
}

FormatColor(color) {
    return Format("0x{:06X}", color)
}

NewGroup(name, enabled := true) {
    return {Name: name, Enabled: enabled, Checks: []}
}

NewCheck() {
    return {Name: "", X: "", Y: "", Color: "", Compare: "EQ", Enabled: true}
}

CopyGroupData(group) {
    copy := NewGroup(group.Name, group.Enabled)
    for check in group.Checks
        copy.Checks.Push(check.Clone())
    return copy
}

CopyConfig(config) {
    copy := config.Clone()
    copy.Groups := []
    for group in config.Groups
        copy.Groups.Push(CopyGroupData(group))
    copy.Clicks := config.Clicks.Clone()
    return copy
}

LoadConfig(path) {
    config := {
        StartKey: "F6", StopKey: "F7", InvKey: "Tab", Target: 0, Groups: [],
        Load: {X: 50, Y: 500, Color: 0x000000},
        Clicks: [{X: 957, Y: 728}, {X: 656, Y: 374}, {X: 920, Y: 547}]
    }
    if !FileExist(path)
        return config
    config.StartKey := IniRead(path, "General", "StartHotkey", config.StartKey)
    config.StopKey := IniRead(path, "General", "StopHotkey", config.StopKey)
    config.InvKey := IniRead(path, "General", "InvKey", config.InvKey)
    config.Load.X := ReadIniInt(path, "General", "LoadX", config.Load.X)
    config.Load.Y := ReadIniInt(path, "General", "LoadY", config.Load.Y)
    if TryParseColor(IniRead(path, "General", "LoadColor", ""), &color)
        config.Load.Color := color
    for index, point in config.Clicks {
        point.X := ReadIniInt(path, "Buttons", "Btn" index "X", point.X)
        point.Y := ReadIniInt(path, "Buttons", "Btn" index "Y", point.Y)
    }

    if IniRead(path, "Roll", "Count", "") = "" {
        config.Groups := ReadLegacyGroups(path)
        return config
    }
    config.Target := ReadIniInt(path, "Roll", "Target")
    Loop ReadIniInt(path, "Roll", "Count") {
        section := "Variant" A_Index
        group := NewGroup(IniRead(path, section, "Name", "Вариант " A_Index), ReadIniInt(path, section, "Enabled", 1))
        Loop ReadIniInt(path, section, "Count")
            group.Checks.Push(ReadIniCheck(path, section "Check" A_Index))
        config.Groups.Push(group)
    }
    return config
}

ReadIniInt(path, section, key, fallback := 0) {
    return TryParseInteger(IniRead(path, section, key, fallback), &number) ? number : fallback
}

ReadIniCheck(path, section) {
    return {
        Name: IniRead(path, section, "Name", ""),
        X: IniRead(path, section, "X", ""),
        Y: IniRead(path, section, "Y", ""),
        Color: IniRead(path, section, "Color", "0x000000"),
        Compare: IniRead(path, section, "Compare", "EQ") = "NE" ? "NE" : "EQ",
        Enabled: ReadIniInt(path, section, "Enabled", 1)
    }
}

ReadLegacyGroups(path) {
    active := []
    disabled := []
    Loop ReadIniInt(path, "Checks", "Count") {
        section := "Check" A_Index
        check := ReadIniCheck(path, section)
        if !TryParseInteger(check.X, &x) || !TryParseInteger(check.Y, &y)
            continue
        if Trim(check.Name) = ""
            check.Name := "Пиксель " A_Index
        if !TryParseColor(check.Color, &color)
            check.Color := "0x000000"
        op := Trim(IniRead(path, section, "Op", "AND"))
        if !check.Enabled {
            check.Enabled := true
            group := NewGroup(check.Name, false)
            group.Checks.Push(check)
            disabled.Push(group)
        } else if !active.Length || op = "OR" || op = "ИЛИ" {
            group := NewGroup(check.Name)
            group.Checks.Push(check)
            active.Push(group)
        } else {
            ; The legacy evaluator folded from the left: (A OR B) AND C becomes
            ; (A AND C) OR (B AND C), keeping the old stop behavior at migration.
            for group in active
                group.Checks.Push(check.Clone())
        }
    }
    for group in active
        if group.Checks.Length > 1
            group.Name .= " + " (group.Checks.Length - 1)
    for group in disabled
        active.Push(group)
    return active
}

SaveConfig(config, path) {
    text := "[General]`r`nStartHotkey=" config.StartKey "`r`nStopHotkey=" config.StopKey
        . "`r`nInvKey=" config.InvKey "`r`nLoadX=" config.Load.X "`r`nLoadY=" config.Load.Y
        . "`r`nLoadColor=" FormatColor(config.Load.Color) "`r`n`r`n[Buttons]`r`n"
    for index, point in config.Clicks
        text .= "Btn" index "X=" point.X "`r`nBtn" index "Y=" point.Y "`r`n"
    text .= "`r`n[Roll]`r`nCount=" config.Groups.Length "`r`nTarget=" config.Target "`r`n"
    for index, group in config.Groups {
        section := "Variant" index
        text .= "`r`n[" section "]`r`n" Format('Name="{1}"', group.Name) "`r`nEnabled=" (!!group.Enabled)
            . "`r`nCount=" group.Checks.Length "`r`n"
        for checkIndex, check in group.Checks {
            text .= "`r`n[" section "Check" checkIndex "]`r`n" Format('Name="{1}"', check.Name)
                . "`r`nEnabled=" (!!check.Enabled)
                . "`r`nX=" check.X "`r`nY=" check.Y "`r`nColor=" check.Color "`r`nCompare=" check.Compare "`r`n"
        }
    }
    temporary := path "." DllCall("GetCurrentProcessId", "uint") ".tmp"
    try {
        file := FileOpen(temporary, "w", "UTF-16")
        if file.Write(text) != StrPut(text, "UTF-16") - 2
            throw Error("Не удалось полностью записать файл.")
        file.Close()
        FileMove(temporary, path, true)
    } finally {
        if IsSet(file)
            file.Close()
        if FileExist(temporary)
            try FileDelete(temporary)
    }
}
