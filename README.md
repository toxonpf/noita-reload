# Noita Reload Helper (English)
- AutoHotkey v2 script (and compiled `.exe`) that auto-restarts Noita runs until your wand/loadout matches a set of pixel checks.
- GUI shows start/stop hotkeys, lets you edit checks, capture pixels with `Ctrl+Alt+P`, and saves settings to `noita_reload.ini`.
- Works with the bundled `noita reload.ahk` or the ready-made `releases/noita reload.exe`.

## Requirements
- Windows.
- Either AutoHotkey v2 installed (to run `noita reload.ahk`) or use the compiled `.exe` from `releases/`.

## Setup
1. Put `noita reload.ahk` (or `releases/noita reload.exe`) and `noita_reload.ini` in the same folder.
2. If using the script, install AutoHotkey v2 and launch the `.ahk`. If using the compiled version, just run the `.exe`.

## Usage
- Main window:
  - `Start`/`Stop` hotkeys default to `F6`/`F7`; you can change them in the fields.
  - `Ctrl+Alt+P` captures the pixel under the cursor for whichever field is currently waiting for a pick.
- Settings window (`Настройки...`):
  - Set inventory key, loading screen pixel coordinates/color (`Load X/Y`, `Load Color`).
  - Set menu button coordinates (used to restart a run after pressing `Esc`).
  - Add up to 10 pixel checks with names, X/Y, expected color, enable/disable, and AND/OR logic. Drag the `<>` handle to reorder.
- Bot flow:
  1) Waits for the black loading pixel to disappear.
  2) Opens inventory, reads all active checks.
  3) If checks pass (respecting AND/OR), closes inventory, notifies, and stops.
  4) Otherwise closes inventory, presses the three menu buttons, and repeats.
- Configuration is auto-saved to `noita_reload.ini` when you click `Сохранить` or start the bot from the GUI.

## Notes
- Keep the script and Noita at the same privilege level (both normal user is usually fine).
- If colors drift due to shaders/filters, recapture pixels in-game with `Ctrl+Alt+P`.

---

# Noita Reload Helper (Русский)
- Скрипт AutoHotkey v2 (и готовый `.exe`), который перезапускает забеги Noita, пока набор пиксельных проверок для посохов/слотов не выполнится.
- Есть GUI: горячие клавиши старт/стоп, редактирование проверок, захват пикселя `Ctrl+Alt+P`, авто-сохранение настроек в `noita_reload.ini`.
- Работает как через `noita reload.ahk`, так и через готовый `releases/noita reload.exe`.

## Требования
- Windows.
- Либо установленный AutoHotkey v2 (для `.ahk`), либо используйте готовый `.exe` из `releases/`.

## Установка
1. Поместите `noita reload.ahk` (или `releases/noita reload.exe`) и `noita_reload.ini` в одну папку.
2. Для скрипта установите AutoHotkey v2 и запустите `.ahk`. Для готовой сборки просто откройте `.exe`.

## Использование
- Главное окно:
  - Горячие клавиши по умолчанию `F6`/`F7`; можно изменить в полях.
  - `Ctrl+Alt+P` захватывает пиксель под курсором для текущего поля выбора.
- Окно настроек (`Настройки...`):
  - Клавиша инвентаря, координаты/цвет пикселя загрузки (`Load X/Y`, `Load Color`).
  - Координаты трёх кнопок меню (после `Esc`) для рестарта забега.
  - До 10 проверок: имя, X/Y, ожидаемый цвет, включено/выключено, логика И/ИЛИ; строки можно перетаскивать за `<>`.
- Работа бота:
  1) Ждёт, пока пропадёт чёрный экран загрузки.
  2) Открывает инвентарь и проверяет все активные точки.
  3) Если условия выполнены (с учётом И/ИЛИ), закрывает инвентарь, сообщает и останавливается.
  4) Иначе закрывает инвентарь, нажимает три кнопки меню и повторяет цикл.
- Настройки сохраняются в `noita_reload.ini` при нажатии `Сохранить` или запуске бота из GUI.

## Примечания
- Запускайте скрипт и игру с одинаковыми правами (обычно достаточно без администратора).
- Если цвет пикселя «уплывает» из-за фильтров/шейдеров, перехватите его заново `Ctrl+Alt+P`.
