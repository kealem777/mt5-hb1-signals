# MT5 HB1_Course — Telegram Signal Scanner

Инструментарий для MetaTrader 5 (MQL5), который считывает торговые сигналы с индикатора `HB1_Course.ex5` и отправляет их в Telegram (в личные сообщения, группу или канал).

## Структура проекта

- `experts/HB1_MultiScanner_Telegram.mq5` (`.ex5`, v1.12) — **основной мультивалютный сканер** (`M15`, `H1`, `H4`). Работает с одного любого графика: автоматически подключает `HB1_Course` к топ-портфелю ликвидных инструментов (Forex G8, металлы, нефть, индексы, топ-крипта) без дублей и синтетики.
- `experts/HB1_Telegram_Notifier.mq5` (`.ex5`, v1.01) — **сканер одного графика**. Считывает объекты-стрелки (`HB1_S_`, `HB1_Z_`, `HB1_ZS_`) и кубик Stop Loss (`HB1_St_`) с текущего графика и при желании прикрепляет скриншот.
- `indicators/HB1_Course.ex5` — скомпилированный индикатор MetaTrader 5.
- `presets/HB1_Telegram_Template.set` — шаблон настроек для MT5 (без секретных ключей).
- `docs/` — техническая архитектура, прогресс и рабочие заметки.
- `.agents/rules/project-standards.md` — переносимые правила проекта.

## Быстрый запуск на новом ПК или Windows VPS

1. Откройте MetaTrader 5 → **Файл** → **Открыть каталог данных** → `MQL5`.
2. Скопируйте файлы проекта:
   - `indicators/HB1_Course.ex5` → `MQL5\Indicators\`
   - `experts/*.mq5` и `experts/*.ex5` → `MQL5\Experts\`
   - `presets/HB1_Telegram_Template.set` → `MQL5\Presets\`
3. Разрешите запросы к Telegram API:
   - В MT5 нажмите `Ctrl + O` (**Сервис → Настройки**) → вкладка **Советники**.
   - Включите **«Разрешить WebRequest для следующих URL»** и добавьте:
     ```text
     https://api.telegram.org
     ```
4. В окне **Навигатор** (`Ctrl + N`) нажмите правой кнопкой по **Советники** → **Обновить**.
5. Перетащите **`HB1_MultiScanner_Telegram`** на любой один график.
6. Во вкладке **Входные параметры** загрузите `HB1_Telegram_Template.set` (или настройте вручную) и укажите свои `InpBotToken` (от `@BotFather`) и `InpChatID`.

> **Важно по безопасности:** никогда не добавляйте реальные `BotToken`, `ChatID` и локальные `.set`-файлы с ключами в Git. Для них в `.gitignore` настроена защита (`*_VIP_*.set`, `*_Personal_*.set`, `*.local.set`, `*.secret.set`, `.env`).
