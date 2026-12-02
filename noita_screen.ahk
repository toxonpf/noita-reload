NoitaScreenRect(window) {
    WinGetClientPos(&x, &y, &w, &h, window)
    if w <= 0 || h <= 0
        throw Error("Окно Noita не видно.")
    return {X: x, Y: y, W: w, H: h, Scale: Min(w / 640, h / 360)}
}

ScreenArea(rect, x1, y1, x2, y2) {
    return [rect.X + Round(x1 * rect.Scale), rect.Y + Round(y1 * rect.Scale),
        Min(rect.X + rect.W - 1, rect.X + Round(x2 * rect.Scale)),
        Min(rect.Y + rect.H - 1, rect.Y + Round(y2 * rect.Scale))]
}

PrepareScreenSearch(window, groups, config) {
    wants := Map()
    for group in groups {
        for check in group.Checks {
            if check.Kind = "pixel"
                continue
            if !wants.Has(check.Kind)
                wants[check.Kind] := Map()
            for choice in check.Choices
                wants[check.Kind][choice] := true
        }
    }
    search := {Wants: wants, Templates: Map(), Colors: Map()}
    if wants.Has("flask") {
        for id in wants["flask"] {
            if !config.FlaskColors.Has(id)
                throw Error("Откройте условие фляги, выберите «" CatalogChoice("flask", id)
                    . "» и нажмите «Снять цвет». Это нужно сделать один раз для выбранного содержимого.")
            search.Colors[id] := config.FlaskColors[id]
        }
    }

    paths := Map()
    for kind in ["spell1", "spell2"] {
        if wants.Has(kind)
            for item in TargetCatalog()[kind].Choices
                paths[item[1]] := "data/ui_gfx/gun_actions/" StrLower(item[1]) ".png"
    }
    if wants.Has("chest")
        for kind in wants["chest"]
            paths[kind] := "data/buildings_gfx/chest_random" (kind = "greater" ? "_super" : "") ".png"
    if !paths.Count
        return search

    folder := NoitaFolder(WinGetPID(window))
    if folder = "" || !FileExist(folder "\data\data.wak")
        throw Error("Рядом с noita.exe не найден data\data.wak. Проверьте установку Noita.")
    rect := NoitaScreenRect(window)
    sprites := ReadNoitaSprites(folder "\data\data.wak", paths)
    for id, bytes in sprites
        search.Templates[id] := NoitaSpriteTemplates(bytes, rect, id = "normal" || id = "greater")
    return search
}

ReadNoitaSprites(path, paths) {
    targetNames := Map()
    for id, filename in paths
        targetNames[filename] := id
    archive := FileOpen(path, "r")
    entries := Map()
    try {
        if archive.Length < 16
            throw Error("Файл data.wak повреждён.")
        archive.Pos := 4
        count := archive.ReadUInt()
        tableEnd := archive.ReadUInt()
        if count > 100000 || tableEnd < 16 || tableEnd > archive.Length
            throw Error("Не удалось прочитать заголовок data.wak.")
        archive.Pos := 16
        Loop count {
            if archive.Pos + 12 > tableEnd
                break
            offset := archive.ReadUInt()
            bytes := archive.ReadUInt()
            length := archive.ReadUInt()
            if !length || length > 1024 || archive.Pos + length > tableEnd
                throw Error("Не удалось прочитать список файлов data.wak.")
            rawName := Buffer(length + 1, 0)
            if archive.RawRead(rawName, length) != length
                throw Error("Не удалось прочитать имя файла из data.wak.")
            filename := StrGet(rawName, "UTF-8")
            if targetNames.Has(filename) {
                if offset < tableEnd || bytes < 8 || bytes > 1000000 || offset + bytes > archive.Length
                    throw Error("Не удалось прочитать изображение из data.wak.")
                entries[targetNames[filename]] := [offset, bytes]
                if entries.Count = paths.Count
                    break
            }
        }
        images := Map()
        for id, filename in paths {
            if !entries.Has(id)
                throw Error("В данных Noita отсутствует изображение " filename ".")
            archive.Pos := entries[id][1]
            data := Buffer(entries[id][2])
            if archive.RawRead(data) != data.Size
                throw Error("Не удалось прочитать изображение " filename ".")
            images[id] := data
        }
        return images
    } finally {
        archive.Close()
    }
}

NoitaSpriteTemplates(bytes, rect, worldSprite) {
    static imaging := StartImaging()
    stream := DllCall("shlwapi\SHCreateMemStream", "ptr", bytes.Ptr, "uint", bytes.Size, "ptr")
    if !stream
        throw Error("Не удалось открыть изображение Noita.")
    bitmap := 0
    try {
        if DllCall("gdiplus\GdipCreateBitmapFromStream", "ptr", stream, "ptr*", &bitmap) || !bitmap
            throw Error("Не удалось прочитать PNG из Noita.")
        width := 0, height := 0
        DllCall("gdiplus\GdipGetImageWidth", "ptr", bitmap, "uint*", &width)
        DllCall("gdiplus\GdipGetImageHeight", "ptr", bitmap, "uint*", &height)
        if width < 1 || height < 1 || width > 128 || height > 128
            throw Error("Неизвестный формат изображения Noita.")
        pixels := []
        Loop height {
            y := A_Index - 1
            Loop width {
                x := A_Index - 1
                argb := 0
                DllCall("gdiplus\GdipBitmapGetPixel", "ptr", bitmap, "int", x, "int", y, "uint*", &argb)
                if argb >> 24 >= 245
                    pixels.Push([x, y, (argb >> 16) & 255, (argb >> 8) & 255, argb & 255])
            }
        }
        if pixels.Length < 10
            throw Error("Изображение Noita не содержит достаточного числа опорных пикселей.")
    } finally {
        if bitmap
            DllCall("gdiplus\GdipDisposeImage", "ptr", bitmap)
        ObjRelease(stream)
    }

    if worldSprite {
        scale := rect.H / 242
        scales := [scale, Round(scale)]
        profiles := [[1, 0, 0, 0, 17], [0.77, 0, 0, 0, 16], [0.55, 0, 0, 0, 14]]
    } else {
        scales := [rect.Scale, Round(rect.Scale)]
        profiles := [[0.268, 29, 23, 22, 9], [1, 0, 0, 0, 12], [0.55, 18, 14, 13, 11]]
    }
    templates := []
    seen := Map()
    for scale in scales {
        if scale < 0.75 || scale > 16
            continue
        scaleId := Format("{:.2f}", scale)
        if seen.Has(scaleId)
            continue
        seen[scaleId] := true
        for profile in profiles
            templates.Push(NoitaSearchBitmap(width, height, pixels, scale, profile))
    }
    if !templates.Length
        throw Error("Размер окна Noita не поддерживается. Увеличьте окно и повторите.")
    return templates
}

StartImaging() {
    startup := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("uint", 1, startup)
    token := 0
    if DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", startup.Ptr, "ptr", 0)
        throw Error("Не удалось запустить обработку изображений Windows.")
    return token
}

class NoitaSearchBitmap {
    __New(width, height, pixels, scale, profile) {
        this.Width := Max(1, Round(width * scale))
        this.Height := Max(1, Round(height * scale))
        info := Buffer(40, 0)
        NumPut("uint", 40, "int", this.Width, "int", -this.Height, "ushort", 1, "ushort", 32, info)
        memory := 0
        this.Handle := DllCall("gdi32\CreateDIBSection", "ptr", 0, "ptr", info.Ptr, "uint", 0
            , "ptr*", &memory, "ptr", 0, "uint", 0, "ptr")
        if !this.Handle
            throw Error("Не удалось создать шаблон распознавания.")
        Loop this.Width * this.Height
            NumPut("uint", 0xFF00FF, memory, (A_Index - 1) * 4)
        for pixel in pixels {
            x := Min(this.Width - 1, Floor((pixel[1] + 0.5) * scale))
            y := Min(this.Height - 1, Floor((pixel[2] + 0.5) * scale))
            red := Min(255, Round(pixel[3] * profile[1] + profile[2]))
            green := Min(255, Round(pixel[4] * profile[1] + profile[3]))
            blue := Min(255, Round(pixel[5] * profile[1] + profile[4]))
            NumPut("uint", (red << 16) | (green << 8) | blue, memory, (y * this.Width + x) * 4)
        }
        this.Options := "*" profile[5] " *TransFF00FF HBITMAP:*" this.Handle
    }

    __Delete() {
        if this.Handle
            DllCall("gdi32\DeleteObject", "ptr", this.Handle)
    }
}

ScreenHasImage(area, templates) {
    for sample in templates {
        if area[3] - area[1] + 1 >= sample.Width && area[4] - area[2] + 1 >= sample.Height
            if ImageSearch(&x, &y, area[1], area[2], area[3], area[4], sample.Options)
                return true
    }
    return false
}

ReadScreenChests(search, rect, state) {
    if !search.Wants.Has("chest")
        return
    area := [rect.X, rect.Y, rect.X + rect.W - 1, rect.Y + rect.H - 1]
    state.Values["chest"] := Map()
    for id in search.Wants["chest"]
        if ScreenHasImage(area, search.Templates[id])
            state.Values["chest"][id] := true
}

ReadScreenInventory(search, rect, state) {
    for slot, kind in ["spell1", "spell2"] {
        if !search.Wants.Has(kind)
            continue
        top := slot = 1 ? 78 : 141
        area := ScreenArea(rect, 22, top, 98, top + 29)
        state.Values[kind] := Map()
        for item in TargetCatalog()[kind].Choices {
            if ScreenHasImage(area, search.Templates[item[1]]) {
                state.Values[kind][item[1]] := true
                break
            }
        }
        if !state.Values[kind].Count
            throw Error("Не удалось распознать «" TargetCatalog()[kind].Label
                . "». Запускайте из обычного забега с закрытым инвентарём. Проверьте клавишу инвентаря и уберите перекрывающие его оверлеи.")
    }
    if search.Wants.Has("flask") {
        state.Values["flask"] := Map()
        for id, point in search.Colors
            if ReadPixel(rect.X + Round(point.X * rect.Scale), rect.Y + Round(point.Y * rect.Scale)) = point.Color
                state.Values["flask"][id] := true
    }
}
