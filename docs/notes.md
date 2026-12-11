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
- Токены ботов и Chat ID храните только в локальных `.set`-файлах (например, `presets/HB1_VIP_Channel.set`, `mt5-terminal/MQL5/Presets/HB1_Personal_*.set`, исключённых через `.gitignore`) или вводите вручную в MT5.

## Быстрый перенос и запуск на втором ПК (Portable MT5)
1. Сделайте `git pull` в папку проекта (`D:\Projects\MT5_HB1_Signals`).
2. Если MT5 перенесён в `mt5-terminal\` внутри проекта (папка добавлена в `.gitignore`), всегда запускайте терминал с флагом `/portable`:
   ```bat
   terminal64.exe /portable
   ```
   Тогда `Bases`, `Config`, `Logs` и `MQL5` не уходят на диск `C:` (`AppData`).
3. Скопируйте из репозитория актуальные файлы в `MQL5\` терминала:
   - `indicators\HB1_Course.ex5` → `MQL5\Indicators\`
   - `experts\VitaNex_AItradeBot.mq5` и `.ex5` → `MQL5\Experts\`
   - `presets\VitaNex_AItradeBot_Template.set` → `MQL5\Presets\`
4. В MT5 включите `Ctrl + O` → **Советники** → **Разрешить WebRequest** → `https://api.telegram.org`, затем **OK**.
5. Откройте 8 графиков `H1` (`BTCUSD`, `XAUUSD`, `EURUSD`, `USDCHF`, `USDJPY`, `USDCAD`, `GBPUSD`, `AUDUSD`), навесьте `HB1_Course` и `VitaNex_AItradeBot`, включите **Алготрейдинг** и загрузите локальный `.set` с `InpBotToken` и `InpChatID` (токен и Chat ID берите из менеджера паролей, в Git не коммитьте).
