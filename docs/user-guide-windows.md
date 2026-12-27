# tVKey for Windows – quick guide

Early version, Windows 10 / 11 64-bit.

## Getting started
1. Extract the whole folder and keep `tVKey.exe` and `tvkey.dll` side by side.
2. Quit UniKey, EVKey or any other Vietnamese input method.
3. Open `tVKey.exe`. Tray icon: red **V** means Vietnamese is on, **E** means it is off.

This version is not code-signed, so Windows SmartScreen may show a warning the first time.

## Shortcuts
| Key | Action |
|---|---|
| `Ctrl + Shift` | Turn Vietnamese on / off (can be changed to `Alt + Z`) |
| `Ctrl + Alt + Z` | Rescue text typed with Vietnamese off: the current line, or the selection |
| `Tab` | Insert the suggestion shown (amounts in words, lunar dates, new addresses, spelling); `Esc` hides it. In Excel, `Tab` still moves to the next cell; click to insert (change it in the first tab) |

Clicking the tray icon also switches on / off. Right-click it for the input method, text conversion, settings and quit.

## Clean up data
Open the *Clean up* tab, paste an Excel column, pick the kind (text, names, phones, dates, amounts, tax / ID numbers), press *Copy* and paste it back. Lines to check carry a note. Data never leaves your computer.

## Old addresses to new ones
- **While typing:** finish `P. Bến Nghé, Q.1` and the address in force since 1 July 2025 appears; press `Tab` to replace it.
- **Whole lists:** open the *Address* tab, paste a column from Excel, press *Copy* and paste it back. Lines to check carry a note in the next column.

## Good to know
- tVKey cannot type into windows running as administrator unless it also runs as administrator.
- Standard Windows password boxes: keys pass straight through. Password boxes in browsers cannot be detected, so turn Vietnamese off there.
- Rescuing a selection uses the clipboard and then restores the old text, but not its formatting.
- Settings are in `tvkey.json` next to the program, or in `%APPDATA%\tinsoftware\tVKey` if that folder is read-only.
- To remove: quit tVKey, turn off *Start with Windows* if you enabled it, then delete the folder.
