#Requires AutoHotkey v2.0
#SingleInstance Ignore

global gConfigFile := A_ScriptDir "\noita_reload.ini"
global gConfig := LoadConfig(gConfigFile)
global gMain := 0, gSettings := 0, gDraft := 0
global gGroupIndex := 0, gCondition := 0
global gTargetOptions := [], gPick := 0, gRun := 0
global gBridgePrefix := A_Temp "\noita-reload-bridge-1-"

CoordMode("Pixel", "Screen")
CoordMode("Mouse", "Screen")
SetWorkingDir(A_ScriptDir)

CreateMain()
if !BindHotkeys(gConfig.StartKey, gConfig.StopKey) {
    gConfig.StartKey := "F6"
    gConfig.StopKey := "F7"
    BindHotkeys(gConfig.StartKey, gConfig.StopKey)
}
RefreshMainTarget()

^!p::CapturePoint()

CreateMain() {
    global gMain, gRun
    gMain := NewWindow("+AlwaysOnTop", "Noita Reload")
    Heading(gMain, "x24 y16 w472 h36", "Noita Reload", 20)
    gMain.AddText("x24 y60 w504 h20", "Что получить в начале забега")
    gMain.AddDropDownList("x24 y84 w504 r12 vTarget").OnEvent("Change", SelectTarget)
    gMain.AddText("x24 y120 w504 h52 c635D53 vTargetNote")

    gMain.AddText("x24 y184 w504 h24 c71501E vStatus", "Готов к запуску")
    gMain.AddText("x24 y208 w504 h44 c635D53 vResult", "Начинайте из забега с закрытым инвентарём")
    gMain.AddButton("x24 y260 w168 h36 Default vStart", "Запустить ролл").OnEvent("Click", (*) => gRun ? StopRoll() : StartRoll())
    gMain.AddButton("x204 y260 w124 h36 vRules", "Настроить").OnEvent("Click", (*) => OpenSettings(1))
    gMain.AddText("x340 y260 w188 h36 Right +0x200 c635D53 vKeys")
    gMain.OnEvent("Close", (*) => ExitApp())
    gMain.Show("w552 h320")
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
    gMain["Keys"].Text := gConfig.StartKey " запуск · " gConfig.StopKey " стоп"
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
        group := gConfig.Groups[gConfig.Target]
        note := ""
        for check in group.Checks {
            if check.Enabled {
                columns := CheckColumns(check)
                note .= (note = "" ? "" : "  И  ") columns[1] " — " columns[2]
            }
            if StrLen(note) >= 130 {
                note := SubStr(note, 1, 127) "…"
                break
            }
        }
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
    global gSettings, gDraft, gConfig, gMain, gRun, gCondition
    if gRun || gCondition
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
    gSettings.AddText("x24 y548 w624 h24 +0x200 c635D53 vSettingsNote", "Захват точки · Ctrl+Alt+P")
    gSettings.AddButton("x668 y544 w140 h32 Default", "Сохранить").OnEvent("Click", SaveAndCloseSettings)
    gSettings.OnEvent("Close", CloseSettings)
    gSettings.OnEvent("Escape", CloseSettings)
    RenderGroups(gDraft.Target)
    tabs.Choose(tab)
    gSettings.Show("w832 h592")
}

CreateRulesTab() {
    global gSettings
    Heading(gSettings, "x36 y56 w240 h24", "Варианты")
    gSettings.AddText("x36 y84 w240 h36 c635D53", "Для поиска через ИЛИ отметьте подходящие варианты")
    groups := gSettings.AddListView("x36 y128 w240 h332 Checked -Multi NoSortHdr vGroups", ["Название"])
    groups.ModifyCol(1, 216)
    groups.OnEvent("ItemFocus", SelectGroup)
    groups.OnEvent("ItemCheck", ToggleGroup)
    groups.OnEvent("ContextMenu", GroupMenu)
    gSettings.AddButton("x36 y468 w240 h32", "Добавить вариант").OnEvent("Click", AddGroup)

    Heading(gSettings, "x296 y56 w500 h24", "Условия варианта")
    gSettings.AddText("x296 y84 w500 h20 c635D53", "Для совпадения должны пройти все условия с галочкой")
    gSettings.AddText("x296 y120 w500 h20", "Название варианта")
    gSettings.AddEdit("x296 y144 w500 h28 vGroupName").OnEvent("Change", RenameGroup)
    checks := gSettings.AddListView("x296 y184 w500 h232 Checked -Multi NoSortHdr vChecks", ["Где искать", "Что подходит"])
    checks.ModifyCol(1, 148)
    checks.ModifyCol(2, 324)
    checks.OnEvent("ItemCheck", ToggleCheck)
    checks.OnEvent("DoubleClick", (ctrl, row) => row ? OpenCondition(row) : 0)
    checks.OnEvent("ContextMenu", ConditionMenu)

    gSettings.AddButton("x296 y428 w172 h32 vAddCheck", "Добавить условие").OnEvent("Click", (*) => OpenCondition())
    gSettings.AddText("x296 y476 w500 h24 c635D53", "Двойной щелчок по условию — изменить")
}

GroupMenu(ctrl, row, *) {
    global gSettings
    if !row
        return
    ctrl.Modify(row, "Select Focus Vis")
    SelectGroup(ctrl, row)
    actions := Menu()
    actions.Add("Переименовать", (*) => gSettings["GroupName"].Focus())
    actions.Add("Дублировать", CopyGroup)
    actions.Add("Удалить вариант", RemoveGroup)
    actions.Show()
}

ConditionMenu(ctrl, row, *) {
    if !row
        return
    actions := Menu()
    actions.Add("Изменить", (*) => OpenCondition(row))
    actions.Add("Удалить условие", (*) => RemoveCheck(row))
    actions.Show()
}

CreateGeneralTab() {
    global gSettings, gDraft
    Heading(gSettings, "x36 y56 w760 h24", "Клавиши")
    gSettings.AddButton("x608 y52 w188 h28", "Установить мод Noita…").OnEvent("Click", InstallBridge)
    for index, item in [["StartKey", "Запуск ролла"], ["StopKey", "Остановка ролла"], ["InvKey", "Инвентарь в Noita"]] {
        x := 36 + (index - 1) * 216
        gSettings.AddText("x" x " y88 w196 h20", item[2])
        gSettings.AddEdit("x" x " y112 w192 h28 v" item[1], gDraft.%item[1]%)
    }
    gSettings.AddText("x36 y148 w760 h20 c635D53", "Инвентарь должен открываться и закрываться одной клавишей, например Tab")

    Heading(gSettings, "x36 y184 w760 h24", "Загрузка при ручных проверках")
    gSettings.AddText("x36 y212 w760 h36 c635D53", "Снимите пиксель с экрана загрузки. Условия по названию получают сигнал о готовности от мода.")
    AddPointHeaders(244, true)
    AddGeneralPoint(268, "Пиксель загрузки", "load", gDraft.Load, true)

    Heading(gSettings, "x36 y316 w760 h24", "Клики для нового забега")
    gSettings.AddText("x36 y344 w760 h20 c635D53", "При несовпадении скрипт нажимает Esc и кликает по трём точкам сверху вниз")
    AddPointHeaders(372)
    for index, caption in ["1. «Новая игра» в меню паузы", "2. Запуск выбранного режима", "3. Подтверждение «Да»"]
        AddGeneralPoint(396 + (index - 1) * 40, caption, "Click" index, gDraft.Clicks[index])
}

InstallBridge(*) {
    folder := NoitaFolder(ProcessExist("noita.exe"))
    folder := DirSelect(folder != "" ? "*" folder : "", 0, "Папка Noita, в которой лежит noita.exe")
    if folder != ""
        InstallBridgeInto(folder)
}

NoitaFolder(pid) {
    folder := ""
    if pid
        try SplitPath(ProcessGetPath(pid), , &folder)
    return folder
}

InstallBridgeInto(folder) {
    if !FileExist(folder "\noita.exe") {
        MsgBox("Выберите папку, где находится noita.exe.", "Noita Reload", "Icon!")
        return
    }
    destination := folder "\mods\noita_reload_bridge"
    try {
        DirCreate(destination)
        FileInstall("noita_reload_bridge\mod.xml", destination "\mod.xml", true)
        FileInstall("noita_reload_bridge\init.lua", destination "\init.lua", true)
    } catch as err {
        MsgBox("Не удалось установить мод.`n" err.Message, "Noita Reload", "Icon!")
        return
    }
    MsgBox("Файлы скопированы. Если мод не появился в меню, перезапустите Noita.`n`n" BridgeSetupHelp(), "Мод установлен")
}

RequireBridge(gameWindow) {
    folder := NoitaFolder(WinGetPID(gameWindow))
    if folder = ""
        return true
    destination := folder "\mods\noita_reload_bridge"
    if FileExist(destination "\mod.xml") && FileExist(destination "\init.lua")
        return true
    if MsgBox("Условия по названию требуют Noita Reload Bridge. Установить мод в папку игры?"
        , "Noita Reload", 0x40034) = "Yes"
        InstallBridgeInto(folder)
    return false
}

BridgeSetupHelp() {
    return "В Noita откройте «Моды», включите «Небезопасные моды» и Noita Reload Bridge. Примените изменения и войдите в обычный забег без паузы."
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
        list.Add(group.Enabled ? "Check" : "", DisplayGroup(group))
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
    for name in ["GroupName", "Checks", "AddCheck"]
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
    global gSettings, gDraft, gGroupIndex
    list := gSettings["Checks"]
    list.Delete()
    if !gGroupIndex
        return
    for check in gDraft.Groups[gGroupIndex].Checks
        list.Add(check.Enabled ? "Check" : "", CheckColumns(check)*)
    if list.GetCount()
        list.Modify(Max(1, Min(wanted, list.GetCount())), "Select Focus Vis")
}

CheckColumns(check) {
    if check.Kind = "pixel" {
        name := check.Name = "" ? "Пиксель" : check.Name
        return ["Экран вручную", name " · " (check.Compare = "NE" ? "≠ " : "= ") check.Color]
    }
    names := ""
    catalog := TargetCatalog()[check.Kind]
    for entry in catalog.Choices
        if HasChoice(check.Choices, entry[1])
            names .= (names = "" ? "" : " или ") entry[2]
    return [catalog.Label, names]
}

HasChoice(choices, value) {
    for choice in choices
        if choice = value
            return true
    return false
}

ToggleCheck(ctrl, row, checked) {
    global gDraft, gGroupIndex
    if !gGroupIndex
        return
    group := gDraft.Groups[gGroupIndex]
    if row >= 1 && row <= group.Checks.Length
        group.Checks[row].Enabled := checked
}

RemoveCheck(row) {
    global gDraft, gGroupIndex
    gDraft.Groups[gGroupIndex].Checks.RemoveAt(row)
    RenderChecks(row)
}

OpenCondition(row := 0) {
    global gCondition, gSettings, gDraft, gGroupIndex
    if !gGroupIndex || gCondition
        return
    check := row ? gDraft.Groups[gGroupIndex].Checks[row] : NewCheck("spell1")
    gCondition := NewWindow("+Owner" gSettings.Hwnd, row ? "Изменить условие" : "Добавить условие")
    gSettings.Opt("+Disabled")
    gCondition.AddText("x24 y20 w492 h20", "Где искать")
    labels := []
    kinds := TargetKinds()
    for kind in kinds
        labels.Push(kind = "pixel" ? "Пиксель инвентаря (вручную)" : TargetCatalog()[kind].Label)
    type := gCondition.AddDropDownList("x24 y44 w492 vKind", labels)
    for index, kind in kinds
        if kind = check.Kind
            type.Choose(index)
    type.OnEvent("Change", (*) => ShowConditionFields())

    gCondition.AddText("x24 y88 w492 h24 c635D53 vChoiceNote")
    choices := gCondition.AddListView("x24 y116 w492 h224 Checked -Multi NoSortHdr -Hdr vChoices", ["Значение"])
    choices.ModifyCol(1, 460)

    gCondition.AddText("x24 y88 w492 h20 vPixelLabel", "Название проверки")
    gCondition.AddEdit("x24 y112 w492 h28 vPixelName", check.Kind = "pixel" ? check.Name : "")
    for field in [["Цвет", "x24 w172", "CompareLabel"], ["RGB", "x204 w96", "ColorLabel"],
        ["X", "x308 w60", "XLabel"], ["Y", "x376 w60", "YLabel"]]
        gCondition.AddText(field[2] " y156 h20 c635D53 v" field[3], field[1])
    comparator := gCondition.AddDropDownList("x24 y180 w172 Choose1 vCompare", ["Совпадает", "Отличается"])
    if check.Kind = "pixel" && check.Compare = "NE"
        comparator.Choose(2)
    for field in [["Color", "x204 w96"], ["X", "x308 w60"], ["Y", "x376 w60"]]
        gCondition.AddEdit(field[2] " y180 h28 vcheck" field[1], check.Kind = "pixel" ? check.%field[1]% : "")
    gCondition.AddButton("x24 y220 w144 h32 vPick", "Снять пиксель").OnEvent("Click", (*) => BeginPick("check"))

    gCondition.AddText("x24 y352 w344 h32 c71501E vConditionError")
    gCondition.AddButton("x388 y348 w128 h36 Default", "Готово").OnEvent("Click", (*) => AcceptCondition(row, check.Enabled))
    gCondition.OnEvent("Close", CloseCondition)
    gCondition.OnEvent("Escape", CloseCondition)
    ShowConditionFields(check.Kind = "pixel" ? [] : check.Choices)
    gCondition.Show("w540 h404")
}

TargetKinds() {
    return ["spell1", "spell2", "flask", "chest", "pixel"]
}

ShowConditionFields(selected := []) {
    global gCondition
    kind := TargetKinds()[gCondition["Kind"].Value]
    isPixel := kind = "pixel"
    gCondition["ConditionError"].Text := ""
    gCondition["ChoiceNote"].Visible := !isPixel
    gCondition["Choices"].Visible := !isPixel
    for name in ["PixelLabel", "PixelName", "CompareLabel", "ColorLabel", "XLabel", "YLabel",
        "Compare", "checkColor", "checkX", "checkY", "Pick"]
        gCondition[name].Visible := isPixel
    if isPixel
        return
    gCondition["ChoiceNote"].Text := "Подойдёт любое из отмеченных значений"
    choices := gCondition["Choices"]
    choices.Delete()
    for item in TargetCatalog()[kind].Choices
        choices.Add(HasChoice(selected, item[1]) ? "Check" : "", item[2])
}

AcceptCondition(row, enabled) {
    global gCondition, gDraft, gGroupIndex
    kind := TargetKinds()[gCondition["Kind"].Value]
    check := NewCheck(kind)
    check.Enabled := enabled
    if kind = "pixel" {
        check.Name := Trim(gCondition["PixelName"].Value)
        check.X := gCondition["checkX"].Value
        check.Y := gCondition["checkY"].Value
        check.Color := gCondition["checkColor"].Value
        check.Compare := gCondition["Compare"].Value = 2 ? "NE" : "EQ"
    } else {
        list := gCondition["Choices"]
        items := TargetCatalog()[kind].Choices
        item := 0
        while item := list.GetNext(item, "Checked")
            check.Choices.Push(items[item][1])
    }
    try NormalizeCheck(check)
    catch as err {
        gCondition["ConditionError"].Text := err.Message
        return
    }

    checks := gDraft.Groups[gGroupIndex].Checks
    if row
        checks[row] := check
    else {
        checks.Push(check)
        row := checks.Length
    }
    CloseCondition()
    RenderChecks(row)
}

CloseCondition(*) {
    global gCondition, gSettings
    gSettings.Opt("-Disabled")
    gCondition.Destroy()
    gCondition := 0
    WinActivate("ahk_id " gSettings.Hwnd)
}

EnabledChecks(group) {
    count := 0
    for check in group.Checks
        count += !!check.Enabled
    return count
}

CloseSettings(*) {
    global gSettings, gDraft, gGroupIndex
    gSettings.Destroy()
    gSettings := 0
    gDraft := 0
    gGroupIndex := 0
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
        for checkIndex, check in group.Checks
            try NormalizeCheck(check)
            catch as err
                return RuleError(err.Message, groupIndex, checkIndex)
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
        field := "Checks"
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
    global gPick, gMain, gSettings, gCondition
    gPick := kind
    if gCondition
        gCondition.Hide()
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
    global gPick, gSettings, gCondition
    if !gPick
        return
    try {
        MouseGetPos(&x, &y)
        fields := gPick = "check" ? gCondition : gSettings
        if gPick = "check" || gPick = "load"
            color := FormatColor(ReadPixel(x, y))
        fields[gPick "X"].Value := x
        fields[gPick "Y"].Value := y
        if IsSet(color)
            fields[gPick "Color"].Value := color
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
    global gPick, gSettings, gMain, gCondition
    gPick := 0
    ToolTip()
    gMain.Show("NA")
    if gCondition {
        gSettings.Show("NA")
        gCondition.Show()
    } else {
        gSettings.Show()
    }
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
    gameWindow := "ahk_id " game
    usesBridge := RollUses(groups, false)
    if usesBridge && !RequireBridge(gameWindow)
        return
    try SaveConfig(gConfig, gConfigFile)
    catch as err {
        MsgBox("Не удалось записать настройки.`n" err.Message, "Noita Reload", "Icon!")
        return
    }

    run := {Window: gameWindow, Stop: false, FocusLost: false, Attempts: 0, Inventory: false}
    usesPixels := RollUses(groups, true)
    request := "", previousWorld := ""
    gRun := run
    SetRunning(true)
    status := "Ролл остановлен"
    detail := ""
    failed := false
    try {
        WinMinimize("ahk_id " gMain.Hwnd)
        WinActivate(run.Window)
        if !WinWaitActive(run.Window, , 2)
            throw Error("Не удалось переключиться на окно Noita.")
        if usesBridge
            request := RequestBridge()
        while CanContinue(run) {
            snapshot := 0
            if usesBridge {
                gMain["Status"].Text := previousWorld = "" ? "Ожидание данных Noita" : "Ожидание нового забега"
                snapshot := WaitForBridge(run, request, previousWorld)
                if !snapshot
                    break
                previousWorld := snapshot.World
            } else if !WaitForLoadingPixel(run, gConfig.Load)
                break
            if usesPixels {
                Send("{" gConfig.InvKey "}")
                run.Inventory := true
                if !WaitDuringRoll(run, 300)
                    break
            }

            run.Attempts += 1
            gMain["Status"].Text := "Ролл идёт · попытка " run.Attempts
            match := FindMatch(groups, ReadPixel, snapshot)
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
        failed := true
        status := "Ошибка ролла"
        detail := err.Message
    } finally {
        if request != ""
            CloseBridgeRequest(request)
        try CloseInventory(run)
        gRun := 0
        SetRunning(false)
        gMain["Status"].Text := status
        gMain["Result"].Text := detail
        WinRestore("ahk_id " gMain.Hwnd)
    }
    if failed {
        WinActivate("ahk_id " gMain.Hwnd)
        MsgBox(detail, "Ролл остановлен", 0x40030)
    }
}

SetRunning(running) {
    global gMain
    for control in ["Target", "Rules"]
        gMain[control].Enabled := !running
    gMain["Start"].Text := running ? "Остановить ролл" : "Запустить ролл"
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

WaitForLoadingPixel(run, point) {
    deadline := A_TickCount + 40000
    while CanContinue(run) {
        if ReadPixel(point.X, point.Y) != point.Color
            return WaitDuringRoll(run, 500)
        if A_TickCount >= deadline
            throw Error("Цвет пикселя загрузки не изменился. Проверьте эту точку в основных настройках.")
        Sleep(50)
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
            parsed := check.Clone()
            try NormalizeCheck(parsed)
            catch as err
                throw Error("Вариант «" group.Name "». " err.Message)
            if parsed.Kind = "pixel"
                parsed.ColorInt := Integer(parsed.Color)
            checks.Push(parsed)
        }
        if checks.Length
            groups.Push({Name: group.Name, Checks: checks})
    }
    return groups
}

RollUses(groups, pixel) {
    for group in groups
        for check in group.Checks
            if (check.Kind = "pixel") = pixel
                return true
    return false
}

FindMatch(groups, getPixel, snapshot := 0) {
    colors := Map()
    for group in groups {
        if !group.Checks.Length
            continue
        passed := true
        for check in group.Checks {
            if !ConditionMatches(check, snapshot, getPixel, colors) {
                passed := false
                break
            }
        }
        if passed
            return group
    }
    return 0
}

ConditionMatches(check, snapshot, getPixel, colors) {
    if check.Kind != "pixel" {
        if snapshot && snapshot.Values.Has(check.Kind)
            for choice in check.Choices
                if snapshot.Values[check.Kind].Has(choice)
                    return true
        return false
    }
    key := check.X ":" check.Y
    if !colors.Has(key)
        colors[key] := getPixel.Call(check.X, check.Y)
    return (colors[key] = check.ColorInt) = (check.Compare = "EQ")
}

NormalizeCheck(check) {
    if check.Kind != "pixel" {
        if !check.Choices.Length
            throw Error("Отметьте хотя бы одно подходящее значение.")
        for choice in check.Choices {
            available := false
            for entry in TargetCatalog()[check.Kind].Choices
                if entry[1] = choice {
                    available := true
                    break
                }
            if !available
                throw Error("Выберите значение из списка стартовых предметов.")
        }
        return
    }
    check.Name := Trim(check.Name)
    if check.Name = ""
        throw Error("Дайте проверке название.")
    if !TryParseInteger(check.X, &x) || !TryParseInteger(check.Y, &y)
        throw Error("Снимите пиксель или укажите целые X и Y.")
    if !TryParseColor(check.Color, &color)
        throw Error("Введите цвет в формате 0xRRGGBB.")
    check.X := x
    check.Y := y
    check.Color := FormatColor(color)
}

TargetCatalog() {
    static catalog := Map(
        "spell1", {Label: "Посох 1", Choices: [
            ["LIGHT_BULLET", "Искровая молния"], ["BOUNCY_ORB", "Энергетическая сфера"],
            ["RUBBER_BALL", "Скачущий взрыв"], ["SPITTER", "Фейерверк"]
        ]},
        "spell2", {Label: "Посох 2", Choices: [
            ["BOMB", "Бомба"], ["DYNAMITE", "Динамит"], ["MINE", "Нестабильный кристалл"],
            ["ROCKET", "Волшебная ракета"], ["GRENADE", "Огненная молния"]
        ]},
        "flask", {Label: "Первая фляга", Choices: [
            ["water", "Вода"], ["magic_liquid_movement_faster", "Акселератиум"], ["mud", "Ил"],
            ["water_swamp", "Болотная вода"], ["water_salt", "Солёная вода"], ["swamp", "Болотная жижа"],
            ["snow", "Снег"], ["blood", "Кровь"], ["acid", "Кислота"],
            ["magic_liquid_polymorph", "Полиморфин"], ["magic_liquid_random_polymorph", "Хаотический полиморфин"],
            ["magic_liquid_berserk", "Берсеркиум"], ["magic_liquid_charm", "Феромон"], ["slime", "Слизь"],
            ["gunpowder_unstable", "Порох"], ["urine", "Моча"], ["gold", "Золото"], ["sima", "Сима"]
        ]},
        "chest", {Label: "Сундук в кадре", Choices: [
            ["normal", "Обычный сундук"], ["greater", "Большой сундук"]
        ]}
    )
    return catalog
}

RequestBridge() {
    global gBridgePrefix
    request := A_NowUTC "-" A_TickCount "-" DllCall("GetCurrentProcessId", "uint")
    file := FileOpen(gBridgePrefix "request", "w", "UTF-8-RAW")
    file.Write(request)
    file.Close()
    return request
}

CloseBridgeRequest(request) {
    global gBridgePrefix
    try {
        if FileRead(gBridgePrefix "request", "UTF-8") = request
            FileDelete(gBridgePrefix "request")
    }
}

WaitForBridge(run, request, previousWorld) {
    global gBridgePrefix
    deadline := A_TickCount + (previousWorld = "" ? 7000 : 40000)
    while CanContinue(run) {
        raw := ""
        try raw := FileRead(gBridgePrefix "state", "UTF-8 m8192")
        snapshot := ParseBridgeSnapshot(raw, request)
        if snapshot && snapshot.World != previousWorld
            return snapshot
        if A_TickCount >= deadline
            throw Error(previousWorld = "" ? "Noita не передала данные о забеге.`n`n" BridgeSetupHelp()
                : "Новый забег не загрузился. Проверьте клики перезапуска.")
        Sleep(60)
    }
    return 0
}

ParseBridgeSnapshot(raw, request) {
    lines := StrSplit(RTrim(raw, "`r`n"), "`n", "`r")
    if lines.Length < 2
        return 0
    header := StrSplit(lines[1], "`t")
    if header.Length != 4 || header[1] != "NoitaReload" || header[2] != request
        || !RegExMatch(header[3], "^\d+-\d+-\d+$") || !RegExMatch(header[4], "^\d+$")
        || lines[lines.Length] != "end`t" header[2] "`t" header[3] "`t" header[4]
        return 0
    values := Map()
    Loop lines.Length - 2 {
        fields := StrSplit(lines[A_Index + 1], "`t")
        if fields.Length != 2 || !TargetCatalog().Has(fields[1]) || !RegExMatch(fields[2], "i)^[a-z0-9_]+$")
            return 0
        if !values.Has(fields[1])
            values[fields[1]] := Map()
        values[fields[1]][fields[2]] := true
    }
    return {World: header[3], Values: values}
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

NewCheck(kind) {
    return kind = "pixel" ? {Kind: kind, Name: "", X: "", Y: "", Color: "", Compare: "EQ", Enabled: true}
        : {Kind: kind, Choices: [], Enabled: true}
}

CopyGroupData(group) {
    copy := NewGroup(group.Name, group.Enabled)
    for check in group.Checks {
        item := check.Clone()
        if item.Kind != "pixel"
            item.Choices := check.Choices.Clone()
        copy.Checks.Push(item)
    }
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
    kind := IniRead(path, section, "Kind", "pixel")
    enabled := ReadIniInt(path, section, "Enabled", 1)
    if TargetCatalog().Has(kind) {
        values := IniRead(path, section, "Values", "")
        return {Kind: kind, Choices: values = "" ? [] : StrSplit(values, ","), Enabled: enabled}
    }
    return {
        Kind: "pixel",
        Name: IniRead(path, section, "Name", ""),
        X: IniRead(path, section, "X", ""),
        Y: IniRead(path, section, "Y", ""),
        Color: IniRead(path, section, "Color", "0x000000"),
        Compare: IniRead(path, section, "Compare", "EQ") = "NE" ? "NE" : "EQ",
        Enabled: enabled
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
            text .= "`r`n[" section "Check" checkIndex "]`r`nKind=" check.Kind "`r`nEnabled=" (!!check.Enabled) "`r`n"
            if check.Kind = "pixel"
                text .= Format('Name="{1}"', check.Name) "`r`nX=" check.X "`r`nY=" check.Y
                    . "`r`nColor=" check.Color "`r`nCompare=" check.Compare "`r`n"
            else {
                values := ""
                for value in check.Choices
                    values .= (values = "" ? "" : ",") value
                text .= "Values=" values "`r`n"
            }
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
