# MT5 HB1_Course — Telegram Signal Scanner

Инструментарий для MetaTrader 5 (MQL5), который считывает торговые сигналы с индикатора `HB1_Course.ex5` и отправляет их в Telegram (в личные сообщения, группу или канал).

## Структура проекта

- `experts/HB1_AutoTrader_Telegram.mq5` (`.ex5`, v2.00) — **новый лёгкий автоторговый советник + Telegram** для 3 ключевых инструментов (`EURUSD`, `XAUUSD`, `BTCUSD`, всего 9 потоков):
  - **M15:** только сигналы в Telegram на открытии новой свечи (точная цена входа, 1% Stop Loss, расчёт TP `1:3` и точный авто-лот под 1% риска).
  - **H1 и H4:** автоматическое открытие сделок с динамическим авто-лотом под **1% риска** от баланса, без фиксированного TP, с **Трал-стопом** (`EURUSD`: 200/400 пт; `XAUUSD`: 500/1000 пт; `BTCUSD`: \$500/\$1000) и уведомлениями в Telegram об открытии и закрытии.
- `experts/HB1_MultiScanner_Telegram.mq5` (`.ex5`, v1.12) — мультивалютный сканер (только сигналы) для топ-портфеля (`M15`, `H1`, `H4`).
- `experts/HB1_Telegram_Notifier.mq5` (`.ex5`, v1.01) — сканер одного графика.
- `indicators/HB1_Course.ex5` — скомпилированный индикатор MetaTrader 5.
- `presets/HB1_AutoTrader_Template.set` и `presets/HB1_Telegram_Template.set` — шаблоны настроек для MT5 (без секретных ключей).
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
5. Перетащите **`HB1_AutoTrader_Telegram`** (для автоторговли на H1/H4 + сигналов M15 по 3 парам) или **`HB1_MultiScanner_Telegram`** (только для сигналов) на любой один график. Для автоторговли обязательно включите кнопку **«Алготрейдинг»** в MT5 и галочку **«Разрешить алгоритмическую торговлю»** во вкладке **«Общие»**.
6. Во вкладке **Входные параметры** загрузите `HB1_AutoTrader_Template.set` (или `HB1_Telegram_Template.set`) и укажите свои `InpBotToken` (от `@BotFather`) и `InpChatID`.

> **Важно по безопасности:** никогда не добавляйте реальные `BotToken`, `ChatID` и локальные `.set`-файлы с ключами в Git. Для них в `.gitignore` настроена защита (`*_VIP_*.set`, `*_Personal_*.set`, `*.local.set`, `*.secret.set`, `.env`).
