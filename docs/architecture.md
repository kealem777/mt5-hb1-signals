# Архитектура проекта MT5 HB1_Course Telegram Scanner

## 1. Общая схема работы

```text
Терминал MetaTrader 5 (Windows ПК или Windows VPS 24/7)
  ├── MQL5\Indicators\HB1_Course.ex5
  └── MQL5\Experts\HB1_MultiScanner_Telegram.ex5  ──► WebRequest (POST) ──► Telegram Bot API
```

- Вычисления происходят нативно внутри MT5 (MQL5), без внешних Python-сервисов и без облачного API брокера.
- В индикаторах MQL5 функция `WebRequest` запрещена платформой, поэтому отправка вынесена в советник-мост (`EA`), который не открывает торговых ордеров и работает по таймеру и тикам.

## 2. Внутренняя структура индикатора `HB1_Course.ex5`

По данным Окна данных (`Ctrl + D`) и Списка объектов (`Ctrl + B`):
- **Буферы подокна индикатора:**
  - Buffer `0`: `Histogram`
  - Buffer `1`: `MACD` (основная линия)
  - Buffer `2`: `Signal` (сигнальная линия)
- **Графические объекты в подокне (`window > 0`):**
  - `HB1_S_<bar>` — пересечение `MACD × Signal` (основная сигнальная стрелка)
  - `HB1_Z_<bar>` — пересечение `MACD × Zero`
  - `HB1_ZS_<bar>` — пересечение `Signal × Zero`
  - Символы Wingdings: `233` (`é`) = BUY / вверх, `234` (`ê`) = SELL / вниз.
- **Графические объекты на основном графике (`window == 0`):**
  - `HB1_Sp_<bar>` — дубли стрелок на свечах (при включённом `Display_arrows_on_chart`)
  - `HB1_St_<bar>` — точки (кубики) `AdjustableStop` (ATR Period `20`, Factor `3.0`, расчёт по экстремумам `High - Factor*ATR` / `Low + Factor*ATR`, переключение по `Close`).

## 3. Модули проекта

### `experts/HB1_AutoTrader_Telegram.mq5` (v2.00)
- **Инструменты:** строго 3 пары (`EURUSD`, `XAUUSD`, `BTCUSD`) = до 9 хэндлов `HB1_Course` (минимальная нагрузка на ОЗУ и ЦП).
- **Тайминг сигнала:** проверка строго закрывшейся свечи (`bar 1` vs `bar 2` по буферам `1` и `2`) в момент открытия новой свечи (`bar 0`).
- **Разделение по ТФ:**
  - `M15`: только сигнал в Telegram (точка входа, SL, TP `1:3`, рекомендуемый авто-лот под 1% риска).
  - `H1` (`InpMagic_H1 = 771001`) и `H4` (`InpMagic_H4 = 771004`): автоматическое открытие сделок через `CTrade` с автоопределением режима исполнения (`FOK`/`IOC`/`RETURN`), без фиксированного TP (`InpUseFixedTP_H1H4 = false`), с трал-стопом и уведомлениями в Telegram при открытии и закрытии (`OnTradeTransaction`).
- **Риск-менеджмент (`ComputeTradePlan`):** расчёт лота по `OrderCalcProfit` (с фоллбэком на тик) строго под `1%` от баланса (`ACCOUNT_BALANCE`), с учётом `SYMBOL_VOLUME_STEP`/`MIN`/`MAX` и `StopsLevel`.
- **Трал (`ManageTrailingStops`, только H1 и H4):** `EURUSD` — `200`/`400` пт (5-знак), `XAUUSD` — `500`/`1000` пт (2-знак = `$5`/`$10`), `BTCUSD` — `$500`/`$1000` движения цены.

### `experts/HB1_MultiScanner_Telegram.mq5` (v1.12)
- **Режимы выбора инструментов (`ENUM_SCAN_MODE`):**
  - `SCAN_TOP_PORTFOLIO` (по умолчанию): отбирает ликвидные инструменты с канонической дедупликацией и анти-шлак фильтром (`IsJunkOrSynthetic`, с разрешением для `Stock Indices`), до лимита `InpMaxSymbols = 100`:
    - Металлы (`XAUUSD`, `XAGUSD`, `XAUEUR`, `XAGEUR`)
    - Нефть (`WTI` / `US Oil`, `Brent` / `UK Brent Oil`)
    - Индексы (`Nasdaq 100`, `S&P 500`, опционально `US30`, `DE40`, `UK100`, `JP225`)
    - Топ крипта (упорядоченный список по капитализации, `InpPort_MaxCrypto = 10`)
    - Основные пары Forex G8 (`EUR`, `USD`, `GBP`, `CHF`, `JPY`, `AUD`, `CAD`, `NZD`, до 28 пар)
  - `SCAN_MARKET_WATCH`: инструменты из «Обзора рынка».
  - `SCAN_CUSTOM_LIST`: список тикеров через запятую.
- **Сканирование:** для каждой пары и включённого таймфрейма (`M15`, `H1`, `H4`) создаются хэндлы `iCustom(sym, tf, "HB1_Course")` и `iATR(sym, tf, 20)`. Считываются буферы `1` и `2` (по умолчанию по закрытию свечи `InpOnlyClosedBar = true`).
- **Stop Loss (`CalcAdjustableStop`):** расчёт трейлинг-стопа по `High/Low ± Factor * ATR` на 200 барах; проверка совпадения стороны кубика с направлением стрелки (`InpFilterByStopColor`).

### `experts/HB1_Telegram_Notifier.mq5` (v1.01)
- Вариант для одного открытого графика с уже добавленным `HB1_Course`.
- Читает стрелки подокна (`HB1_S_`, `HB1_Z_`, `HB1_ZS_`) и ближайший кубик (`HB1_St_`), прикладывает скриншот через `ChartScreenShot` + `multipart/form-data`.

## 4. Технические требования MQL5
- Исходные `.mq5` и пресеты `.set` хранятся в кодировке **UTF-16LE с BOM (`FF FE`)** для корректной кириллицы в MT5 и Telegram.
- Для `WebRequest` и `FileReadArray` используются строго знаковые массивы `char[]` с удалением завершающего `\0` после `StringToCharArray(..., CP_UTF8)`.
- В `SymbolInfoInteger` для режима расчёта используется `SYMBOL_TRADE_CALC_MODE`, а значения сравниваются с `SYMBOL_CALC_MODE_FOREX` / `SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE`.
