# Заметки и полезные команды

## Компиляция MQL5 из командной строки (Windows PowerShell)

```powershell
$mq5 = "D:\Projects\MT5_HB1_Signals\experts\HB1_MultiScanner_Telegram.mq5"
$log = "D:\Temp\compile_hb1_multi.log"
Start-Process -FilePath "D:\Program Files\MetaTrader 5\metaeditor64.exe" -ArgumentList "/compile:`"$mq5`" /log:`"$log`"" -Wait
Get-Content $log
```

## Кодировка файлов

MetaEditor 5 корректно отображает кириллицу во входных параметрах (`input`) только в файлах **UTF-16LE с BOM (`FF FE`)**.
Если файл редактировался в UTF-8, перед компиляцией пересохраните его:

```powershell
$text = [System.IO.File]::ReadAllText($mq5, [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText($mq5, $text, [System.Text.Encoding]::Unicode)
```

## Особенности брокера (Deriv-Demo)
- Индексы (`US Tech 100`, `US 500` и др.) находятся в категории `Stock Indices` — в анти-шлак фильтре разрешены пути с `indic`/`index`.
- Нефть может называться с пробелом (например, `UK Brent Oil`, `US Oil`).

## Безопасность и VPS
- **MetaQuotes VPS (встроенный)** не подходит для этого проекта, так как в нём заблокирован `WebRequest`. Используйте обычный Windows VPS с RDP.
- После изменения `.mq5` на другом ПК не забудьте перекомпилировать `.ex5` и скопировать обновлённый файл в `MQL5\Experts\` вашего терминала.
- Токены ботов и Chat ID храните только в локальных `.set`-файлах (например, `presets/HB1_VIP_Channel.set`, исключённых через `.gitignore`) или вводите вручную в MT5.
