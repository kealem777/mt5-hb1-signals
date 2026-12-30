//+------------------------------------------------------------------+
//|                                       VitaNex_StatsPublisher.mq5 |
//|   Read-only anonymized JSON statistics exporter for web dashboard|
//+------------------------------------------------------------------+
#property copyright "VitaNex_AItradeBot"
#property version   "1.00"
#property strict
#property description "Read-only anonymized JSON exporter (no trading, no DLLs, no account/broker/demo leaks)."

input string InpOutputFile        = "vitanex_live_stats.json";   // Output JSON file inside MQL5\Files
input int    InpUpdateIntervalSec = 60;                          // Export interval (seconds)
input string InpBotLabel          = "VitaNex AItradeBot v5.05";  // Public display label
input int    InpMaxRecentTrades   = 15;                          // Max recent closed trades in JSON

ulong    g_lastExportMs = 0;
bool     g_dirtyExport  = false;

struct ClosedTradeRec
{
   datetime closeTime;
   string   symbol;
   string   side;
   double   profitUsd;
   double   gainPct;
};

struct EquityPointRec
{
   string label;
   double gainPct;
   double profitUsd;
};

struct MonthBucketRec
{
   string key;
   double profitUsd;
   int    trades;
};

string JsonEsc(const string s)
{
   string out = s;
   StringReplace(out, "\\", "\\\\");
   StringReplace(out, "\"", "\\\"");
   StringReplace(out, "\r", "");
   StringReplace(out, "\n", " ");
   return out;
}

string FmtIsoUtc(const datetime ts)
{
   MqlDateTime dt;
   TimeToStruct(ts, dt);
   return StringFormat("%04d-%02d-%02dT%02d:%02d:%02dZ",
                       dt.year, dt.mon, dt.day, dt.hour, dt.min, dt.sec);
}

string FmtDateTimeShort(const datetime ts)
{
   MqlDateTime dt;
   TimeToStruct(ts, dt);
   return StringFormat("%04d-%02d-%02d %02d:%02d",
                       dt.year, dt.mon, dt.day, dt.hour, dt.min);
}

string FmtDateShort(const datetime ts)
{
   MqlDateTime dt;
   TimeToStruct(ts, dt);
   return StringFormat("%02d.%02d", dt.day, dt.mon);
}

string FmtMonthKey(const datetime ts)
{
   MqlDateTime dt;
   TimeToStruct(ts, dt);
   return StringFormat("%04d-%02d", dt.year, dt.mon);
}

void AddMonthBucket(MonthBucketRec &buckets[], const string key, const double pnl)
{
   int n = ArraySize(buckets);
   for(int i = 0; i < n; i++)
   {
      if(buckets[i].key == key)
      {
         buckets[i].profitUsd += pnl;
         buckets[i].trades++;
         return;
      }
   }
   ArrayResize(buckets, n + 1);
   buckets[n].key       = key;
   buckets[n].profitUsd = pnl;
   buckets[n].trades    = 1;
}

void ExportStatsJson()
{
   if(!TerminalInfoInteger(TERMINAL_CONNECTED) || AccountInfoDouble(ACCOUNT_BALANCE) <= 0.0)
      return;

   datetime srvNow = TimeCurrent();
   datetime gmtNow = TimeGMT();
   if(srvNow <= 0) srvNow = gmtNow;
   if(gmtNow <= 0) gmtNow = srvNow;

   if(!HistorySelect(0, srvNow + 3600))
      return;

   double balanceNow = AccountInfoDouble(ACCOUNT_BALANCE);
   int    hTotal     = HistoryDealsTotal();

   // Pass 1: initial deposit & earliest timestamp
   double   totalDeposits = 0.0;
   double   closedPnlAll  = 0.0;
   datetime firstTs       = 0;

   for(int i = 0; i < hTotal; i++)
   {
      ulong dTicket = HistoryDealGetTicket(i);
      if(dTicket == 0) continue;
      ENUM_DEAL_TYPE  dType  = (ENUM_DEAL_TYPE)HistoryDealGetInteger(dTicket, DEAL_TYPE);
      ENUM_DEAL_ENTRY dEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dTicket, DEAL_ENTRY);
      datetime        dTime  = (datetime)HistoryDealGetInteger(dTicket, DEAL_TIME);

      if(dType == DEAL_TYPE_BALANCE)
      {
         double amt = HistoryDealGetDouble(dTicket, DEAL_PROFIT);
         totalDeposits += amt;
         if(firstTs == 0 || (dTime > 0 && dTime < firstTs))
            firstTs = dTime;
      }
      else if((dType == DEAL_TYPE_BUY || dType == DEAL_TYPE_SELL) &&
              (dEntry == DEAL_ENTRY_OUT || dEntry == DEAL_ENTRY_INOUT || dEntry == DEAL_ENTRY_OUT_BY))
      {
         double pnl = HistoryDealGetDouble(dTicket, DEAL_PROFIT)
                    + HistoryDealGetDouble(dTicket, DEAL_SWAP)
                    + HistoryDealGetDouble(dTicket, DEAL_COMMISSION)
                    + HistoryDealGetDouble(dTicket, DEAL_FEE);
         closedPnlAll += pnl;
         if(firstTs == 0 || (dTime > 0 && dTime < firstTs))
            firstTs = dTime;
      }
   }

   double initialDeposit = (totalDeposits > 0.0) ? totalDeposits : (balanceNow - closedPnlAll);
   if(initialDeposit <= 0.0)
      initialDeposit = (balanceNow > 0.0) ? balanceNow : 1.0;

   // Live floating PnL
   double floatingUsd   = 0.0;
   int    openPositions = 0;
   int    posTot        = PositionsTotal();
   for(int i = 0; i < posTot; i++)
   {
      ulong pt = PositionGetTicket(i);
      if(pt == 0) continue;
      openPositions++;
      floatingUsd += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }

   // Pass 2: closed trades, monthly buckets, curve & max drawdown
   MqlDateTime nowDt;
   TimeToStruct(srvNow, nowDt);
   datetime todayStart = srvNow - (srvNow % 86400);
   string   curMonth   = StringFormat("%04d-%02d", nowDt.year, nowDt.mon);

   ClosedTradeRec trades[];
   EquityPointRec rawCurve[];
   MonthBucketRec months[];

   ArrayResize(rawCurve, 1);
   rawCurve[0].label     = (firstTs > 0) ? FmtDateShort(firstTs) : FmtDateShort(srvNow);
   rawCurve[0].gainPct   = 0.0;
   rawCurve[0].profitUsd = 0.0;

   double cumPnl        = 0.0;
   double peakEquity    = initialDeposit;
   double maxDrawdown   = 0.0;
   int    totalTrades   = 0;
   int    winTrades     = 0;
   int    lossTrades    = 0;
   double grossProfit   = 0.0;
   double grossLoss     = 0.0;
   double todayClosed   = 0.0;
   double monthClosed   = 0.0;

   for(int i = 0; i < hTotal; i++)
   {
      ulong dTicket = HistoryDealGetTicket(i);
      if(dTicket == 0) continue;
      ENUM_DEAL_TYPE  dType  = (ENUM_DEAL_TYPE)HistoryDealGetInteger(dTicket, DEAL_TYPE);
      ENUM_DEAL_ENTRY dEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dTicket, DEAL_ENTRY);
      if(dType != DEAL_TYPE_BUY && dType != DEAL_TYPE_SELL) continue;
      if(dEntry != DEAL_ENTRY_OUT && dEntry != DEAL_ENTRY_INOUT && dEntry != DEAL_ENTRY_OUT_BY) continue;

      datetime dTime = (datetime)HistoryDealGetInteger(dTicket, DEAL_TIME);
      string   dSym  = HistoryDealGetString(dTicket, DEAL_SYMBOL);
      double   pnl   = HistoryDealGetDouble(dTicket, DEAL_PROFIT)
                     + HistoryDealGetDouble(dTicket, DEAL_SWAP)
                     + HistoryDealGetDouble(dTicket, DEAL_COMMISSION)
                     + HistoryDealGetDouble(dTicket, DEAL_FEE);
      // Exit deal type is opposite to original position direction
      string side = (dType == DEAL_TYPE_SELL) ? "BUY" : "SELL";

      totalTrades++;
      if(pnl > 0.0)      { winTrades++;  grossProfit += pnl; }
      else if(pnl < 0.0) { lossTrades++; grossLoss   += MathAbs(pnl); }

      cumPnl += pnl;
      double curEq = initialDeposit + cumPnl;
      if(curEq > peakEquity) peakEquity = curEq;
      if(peakEquity > 0.0)
      {
         double dd = (peakEquity - curEq) / peakEquity * 100.0;
         if(dd > maxDrawdown) maxDrawdown = dd;
      }

      if(dTime >= todayStart)
         todayClosed += pnl;

      string mKey = FmtMonthKey(dTime);
      if(mKey == curMonth)
         monthClosed += pnl;
      AddMonthBucket(months, mKey, pnl);

      int trIdx = ArraySize(trades);
      ArrayResize(trades, trIdx + 1);
      trades[trIdx].closeTime = dTime;
      trades[trIdx].symbol    = dSym;
      trades[trIdx].side      = side;
      trades[trIdx].profitUsd = pnl;
      trades[trIdx].gainPct   = (initialDeposit > 0.0) ? (pnl / initialDeposit * 100.0) : 0.0;

      int cIdx = ArraySize(rawCurve);
      ArrayResize(rawCurve, cIdx + 1);
      rawCurve[cIdx].label     = FmtDateShort(dTime);
      rawCurve[cIdx].gainPct   = (initialDeposit > 0.0) ? (cumPnl / initialDeposit * 100.0) : 0.0;
      rawCurve[cIdx].profitUsd = cumPnl;
   }

   // Include live floating equity in totals & max drawdown
   double totalPnl   = cumPnl + floatingUsd;
   double liveEquity = initialDeposit + totalPnl;
   if(liveEquity > peakEquity) peakEquity = liveEquity;
   if(peakEquity > 0.0)
   {
      double liveDd = (peakEquity - liveEquity) / peakEquity * 100.0;
      if(liveDd > maxDrawdown) maxDrawdown = liveDd;
   }

   double gainPct      = (initialDeposit > 0.0) ? (totalPnl / initialDeposit * 100.0) : 0.0;
   double dailyPct     = (initialDeposit > 0.0) ? ((todayClosed + floatingUsd) / initialDeposit * 100.0) : 0.0;
   double monthlyPct   = (initialDeposit > 0.0) ? ((monthClosed + floatingUsd) / initialDeposit * 100.0) : 0.0;
   double winRatePct   = (totalTrades > 0) ? ((double)winTrades / (double)totalTrades * 100.0) : 0.0;
   double profitFactor = (grossLoss > 0.0) ? (grossProfit / grossLoss) : (grossProfit > 0.0 ? 99.99 : 0.0);

   // Append LIVE point
   int liveIdx = ArraySize(rawCurve);
   ArrayResize(rawCurve, liveIdx + 1);
   rawCurve[liveIdx].label     = "LIVE";
   rawCurve[liveIdx].gainPct   = gainPct;
   rawCurve[liveIdx].profitUsd = totalPnl;

   // Downsample curve cleanly if > 120 points (always keep first & last)
   EquityPointRec finalCurve[];
   int rawLen = ArraySize(rawCurve);
   int maxPts = 120;
   if(rawLen <= maxPts)
   {
      ArrayResize(finalCurve, rawLen);
      for(int k = 0; k < rawLen; k++)
         finalCurve[k] = rawCurve[k];
   }
   else
   {
      ArrayResize(finalCurve, maxPts);
      for(int k = 0; k < maxPts; k++)
      {
         int src = (int)MathRound((double)k * (double)(rawLen - 1) / (double)(maxPts - 1));
         if(src < 0) src = 0;
         if(src >= rawLen) src = rawLen - 1;
         finalCurve[k] = rawCurve[src];
      }
      finalCurve[0] = rawCurve[0];
      finalCurve[maxPts - 1] = rawCurve[rawLen - 1];
   }

   // Build strictly anonymized JSON (NO login, NO broker, NO server, NO Demo word)
   string json = "{\n";
   json += "  \"name\": \"" + JsonEsc(InpBotLabel) + "\",\n";
   json += "  \"updatedAt\": \"" + FmtIsoUtc(gmtNow) + "\",\n";
   json += "  \"serverTime\": \"" + FmtDateTimeShort(srvNow) + "\",\n";
   json += "  \"timeframe\": \"H1\",\n";
   json += "  \"metrics\": {\n";
   json += "    \"gainPct\": " + DoubleToString(gainPct, 2) + ",\n";
   json += "    \"dailyPct\": " + DoubleToString(dailyPct, 2) + ",\n";
   json += "    \"monthlyPct\": " + DoubleToString(monthlyPct, 2) + ",\n";
   json += "    \"drawdownPct\": " + DoubleToString(maxDrawdown, 2) + ",\n";
   json += "    \"profitUsd\": " + DoubleToString(totalPnl, 2) + ",\n";
   json += "    \"closedProfitUsd\": " + DoubleToString(cumPnl, 2) + ",\n";
   json += "    \"floatingUsd\": " + DoubleToString(floatingUsd, 2) + ",\n";
   json += "    \"totalTrades\": " + IntegerToString(totalTrades) + ",\n";
   json += "    \"winningTrades\": " + IntegerToString(winTrades) + ",\n";
   json += "    \"losingTrades\": " + IntegerToString(lossTrades) + ",\n";
   json += "    \"winRatePct\": " + DoubleToString(winRatePct, 1) + ",\n";
   json += "    \"profitFactor\": " + DoubleToString(profitFactor, 2) + ",\n";
   json += "    \"openPositions\": " + IntegerToString(openPositions) + "\n";
   json += "  },\n";

   // equityCurve
   json += "  \"equityCurve\": [\n";
   int fcLen = ArraySize(finalCurve);
   for(int i = 0; i < fcLen; i++)
   {
      json += StringFormat("    {\"label\":\"%s\",\"gainPct\":%.2f,\"profitUsd\":%.2f}%s\n",
                           JsonEsc(finalCurve[i].label),
                           finalCurve[i].gainPct,
                           finalCurve[i].profitUsd,
                           (i < fcLen - 1 ? "," : ""));
   }
   json += "  ],\n";

   // monthly
   json += "  \"monthly\": [\n";
   int mLen = ArraySize(months);
   for(int i = 0; i < mLen; i++)
   {
      double mPct = (initialDeposit > 0.0) ? (months[i].profitUsd / initialDeposit * 100.0) : 0.0;
      json += StringFormat("    {\"month\":\"%s\",\"gainPct\":%.2f,\"profitUsd\":%.2f,\"trades\":%d}%s\n",
                           JsonEsc(months[i].key),
                           mPct,
                           months[i].profitUsd,
                           months[i].trades,
                           (i < mLen - 1 ? "," : ""));
   }
   json += "  ],\n";

   // recentTrades (newest first)
   json += "  \"recentTrades\": [\n";
   int tLen = ArraySize(trades);
   int maxOut = MathMax(1, InpMaxRecentTrades);
   int outCount = MathMin(tLen, maxOut);
   for(int k = 0; k < outCount; k++)
   {
      int idx = tLen - 1 - k;
      json += StringFormat("    {\"symbol\":\"%s\",\"side\":\"%s\",\"profitUsd\":%.2f,\"gainPct\":%.2f,\"closedAt\":\"%s\"}%s\n",
                           JsonEsc(trades[idx].symbol),
                           JsonEsc(trades[idx].side),
                           trades[idx].profitUsd,
                           trades[idx].gainPct,
                           FmtDateTimeShort(trades[idx].closeTime),
                           (k < outCount - 1 ? "," : ""));
   }
   json += "  ]\n";
   json += "}\n";

   string tmpFile = "vitanex_live_stats.tmp";
   int h = FileOpen(tmpFile, FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(h == INVALID_HANDLE)
   {
      Print("VitaNex_StatsPublisher: FileOpen failed err=", GetLastError());
      return;
   }
   FileWriteString(h, json);
   FileClose(h);

   if(!FileMove(tmpFile, 0, InpOutputFile, FILE_REWRITE))
      Print("VitaNex_StatsPublisher: FileMove failed err=", GetLastError());

   g_lastExportMs = GetTickCount64();
   g_dirtyExport  = false;
}

int OnInit()
{
   int sec = MathMax(15, InpUpdateIntervalSec);
   EventSetTimer(sec);
   ExportStatsJson();
   PrintFormat("VitaNex_StatsPublisher v1.00 initialized: file=%s interval=%ds", InpOutputFile, sec);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
}

void OnTimer()
{
   ExportStatsJson();
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      ulong nowMs = GetTickCount64();
      if(g_lastExportMs == 0 || (nowMs - g_lastExportMs) >= 3000)
         ExportStatsJson();
      else
         g_dirtyExport = true;
   }
}

void OnTick()
{
   if(g_dirtyExport)
   {
      ulong nowMs = GetTickCount64();
      if(nowMs - g_lastExportMs >= 3000)
         ExportStatsJson();
   }
}
//+------------------------------------------------------------------+
