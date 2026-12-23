//SMCFVGSweep
//+------------------------------------------------------------------+
//| Copyright 2026, Grow Algo                                      |
//| Telegram: @growalgobot | growalgo_freebot                           |
//+------------------------------------------------------------------+
#property copyright "Grow Algo"
#property link      "https://t.me/growalgobot"
#property version   "1.00"

#include <Trade\Trade.mqh>

enum ENUM_MITIGATION
  {
   MITIGATION_50  = 0, // 50% Zone
   MITIGATION_100 = 1  // 100% Full
  };

input group "HTF Settings"
input ENUM_TIMEFRAMES InpHTFTimeframe      = PERIOD_H1;     // HTF Timeframe
input int             InpHTFSwingLength    = 5;             // HTF Swing Lookback (L/R pivot legs)
input int             InpMaxFVGCount       = 10;            // Max Active FVGs Stored (1..30)
input ENUM_MITIGATION InpMitigationMode    = MITIGATION_50; // Mitigation Type

input group "LTF Entry Logic"
input int             InpSweepLookback     = 10;            // Liquidity Sweep Lookback
input double          InpBodyFilterRatio   = 0.3;           // Displacement Candle Min Body/ATR

input group "Trading Sessions & Timezone"
input bool            InpUseKillzones      = true;          // Enable Killzones Filter
input string          InpLondonSession     = "07:00-10:00"; // London Killzone (UTC)
input string          InpNYSession         = "12:00-15:00"; // New York Killzone (UTC)
input int             InpBrokerUTCOffset   = 2;             // Broker Server Timezone Offset from UTC (hours)

input group "Risk Management"
input double          InpRiskPerTradePct   = 1.0;           // Risk Per Trade (%) of Equity
input double          InpSlAtrMult         = 0.5;           // SL ATR Buffer Multiplier
input double          InpTP1Ratio          = 1.5;           // Take Profit 1 (R-Multiple)
input double          InpTP2Ratio          = 3.0;           // Take Profit 2 (R-Multiple)
input bool            InpExitOnHTFChoch    = true;          // Exit Remaining on HTF Counter-CHoCH

input group "Visuals & HUD"
input color           InpBullFVGColor      = C'0,128,0';    // Bullish FVG Color
input color           InpBearFVGColor      = C'178,34,34';  // Bearish FVG Color
input bool            InpShowDashboard     = true;          // Show Live HUD Dashboard
input ulong           InpMagicNumber       = 20241028;      // EA Magic Number
input ulong           InpSlippage          = 10;            // Max Slippage (points)

#define ATR_PERIOD 14
#define OBJ_PREFIX "SMCFVG_"

struct FVG_Data
  {
   double            top;
   double            bottom;
   bool              isBull;
   datetime          timeStart;
   string            boxName;
  };

FVG_Data g_fvgs[];
CTrade   g_trade;

int      g_tr        = 0;
bool     g_hasSH     = false;
bool     g_hasSL     = false;
bool     g_hBr       = false;
bool     g_lBr       = false;
double   g_sH        = 0.0;
double   g_sL        = 0.0;
datetime g_sHt       = 0;
datetime g_sLt       = 0;

bool     g_bullChoch = false;
bool     g_bullBos   = false;
bool     g_bearChoch = false;
bool     g_bearBos   = false;

datetime g_lastHTFTime = 0;
datetime g_lastBarTime = 0;
bool     g_htfInit     = false;

int      g_maxFVG   = 10;
int      g_lonStart = 0;
int      g_lonEnd   = 0;
int      g_nyStart  = 0;
int      g_nyEnd    = 0;
bool     g_lonOk    = false;
bool     g_nyOk     = false;

bool     g_isHedging     = true;
double   g_tp1Level      = 0.0;
bool     g_partialDone   = false;
bool     g_tp1Seen       = false;
int      g_prevPosCount  = 0;
long     g_objCounter    = 0;

//+------------------------------------------------------------------+
string GVName(const string sfx)
  {
   return(OBJ_PREFIX + _Symbol + "_" + (string)InpMagicNumber + "_" + sfx);
  }

//+------------------------------------------------------------------+
void SaveState()
  {
   GlobalVariableSet(GVName("TP1"), g_tp1Level);
   GlobalVariableSet(GVName("PD"), g_partialDone ? 1.0 : 0.0);
   GlobalVariableSet(GVName("SEEN"), g_tp1Seen ? 1.0 : 0.0);
  }

//+------------------------------------------------------------------+
void LoadState()
  {
   if(GlobalVariableCheck(GVName("TP1")))
      g_tp1Level = GlobalVariableGet(GVName("TP1"));
   if(GlobalVariableCheck(GVName("PD")))
      g_partialDone = (GlobalVariableGet(GVName("PD")) > 0.5);
   if(GlobalVariableCheck(GVName("SEEN")))
      g_tp1Seen = (GlobalVariableGet(GVName("SEEN")) > 0.5);
  }

//+------------------------------------------------------------------+
void ClearState()
  {
   g_tp1Level    = 0.0;
   g_partialDone = false;
   g_tp1Seen     = false;
   if(GlobalVariableCheck(GVName("TP1")))
      GlobalVariableDel(GVName("TP1"));
   if(GlobalVariableCheck(GVName("PD")))
      GlobalVariableDel(GVName("PD"));
   if(GlobalVariableCheck(GVName("SEEN")))
      GlobalVariableDel(GVName("SEEN"));
  }

//+------------------------------------------------------------------+
void Notify(const string msg)
  {
   string full = "SMCFVGSweep [" + _Symbol + "]: " + msg;
   Alert(full);
   if(!MQLInfoInteger(MQL_TESTER) && TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED))
     {
      if(!SendNotification(full))
         Print("SendNotification failed: ", GetLastError());
     }
  }

//+------------------------------------------------------------------+
bool RetOK(const uint rc)
  {
   return(rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED || rc == TRADE_RETCODE_DONE_PARTIAL);
  }

//+------------------------------------------------------------------+
int VolDigits(const double step)
  {
   int d = 0;
   double s = step;
   while(MathAbs(s - MathRound(s)) > 1e-8 && d < 8)
     {
      s *= 10.0;
      d++;
     }
   return(d);
  }

//+------------------------------------------------------------------+
double NormalizeLot(const double lot)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mx   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0.0)
      step = 0.01;
   double v = MathFloor(lot / step + 1e-9) * step;
   if(mx > 0.0 && v > mx)
      v = mx;
   if(v < 0.0)
      v = 0.0;
   return(NormalizeDouble(v, VolDigits(step)));
  }

//+------------------------------------------------------------------+
double NormalizePrice(const double p)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double v = p;
   if(ts > 0.0)
      v = MathRound(p / ts) * ts;
   return(NormalizeDouble(v, _Digits));
  }

//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFilling()
  {
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_FOK) != 0)
      return(ORDER_FILLING_FOK);
   if((fm & SYMBOL_FILLING_IOC) != 0)
      return(ORDER_FILLING_IOC);
   return(ORDER_FILLING_RETURN);
  }

//+------------------------------------------------------------------+
bool ParseHM(const string src, int &mins)
  {
   string t = src;
   StringTrimLeft(t);
   StringTrimRight(t);
   int hh = 0, mm = 0;
   string hm[];
   int parts = StringSplit(t, ':', hm);
   if(parts == 2)
     {
      hh = (int)StringToInteger(hm[0]);
      mm = (int)StringToInteger(hm[1]);
     }
   else
      if(parts == 1 && StringLen(t) == 4)
        {
         hh = (int)StringToInteger(StringSubstr(t, 0, 2));
         mm = (int)StringToInteger(StringSubstr(t, 2, 2));
        }
      else
         return(false);
   if(hh < 0 || hh > 24 || mm < 0 || mm > 59)
      return(false);
   mins = hh * 60 + mm;
   return(true);
  }

//+------------------------------------------------------------------+
bool ParseSession(const string s, int &st, int &en)
  {
   st = 0;
   en = 0;
   string parts[];
   if(StringSplit(s, '-', parts) != 2)
      return(false);
   int a = 0, b = 0;
   if(!ParseHM(parts[0], a) || !ParseHM(parts[1], b))
      return(false);
   st = a;
   en = b;
   return(true);
  }

//+------------------------------------------------------------------+
bool InSession(const int m, const int st, const int en)
  {
   if(st < en)
      return(m >= st && m < en);
   if(st > en)
      return(m >= st || m < en);
   return(false);
  }

//+------------------------------------------------------------------+
bool IsInKillzone(const datetime barTime)
  {
   if(!InpUseKillzones)
      return(true);
   datetime utc = (datetime)((long)barTime - (long)InpBrokerUTCOffset * 3600);
   MqlDateTime dt;
   TimeToStruct(utc, dt);
   int m = dt.hour * 60 + dt.min;
   bool lon = g_lonOk && InSession(m, g_lonStart, g_lonEnd);
   bool ny  = g_nyOk && InSession(m, g_nyStart, g_nyEnd);
   return(lon || ny);
  }

//+------------------------------------------------------------------+
double TrueRange(const MqlRates &r[], const int i)
  {
   return(MathMax(r[i].high - r[i].low,
                  MathMax(MathAbs(r[i].high - r[i + 1].close), MathAbs(r[i].low - r[i + 1].close))));
  }

//+------------------------------------------------------------------+
double WilderATR(const MqlRates &r[], const int cnt)
  {
   int oldest = cnt - 2;
   if(oldest - ATR_PERIOD + 1 < 1)
      return(0.0);
   double sum = 0.0;
   for(int i = oldest; i > oldest - ATR_PERIOD; i--)
      sum += TrueRange(r, i);
   double atr = sum / (double)ATR_PERIOD;
   for(int i = oldest - ATR_PERIOD; i >= 1; i--)
      atr = (atr * (ATR_PERIOD - 1.0) + TrueRange(r, i)) / (double)ATR_PERIOD;
   return(atr);
  }

//+------------------------------------------------------------------+
void RemoveFVG(const int idx)
  {
   int n = ArraySize(g_fvgs);
   if(idx < 0 || idx >= n)
      return;
   for(int j = idx; j < n - 1; j++)
      g_fvgs[j] = g_fvgs[j + 1];
   ArrayResize(g_fvgs, n - 1);
  }

//+------------------------------------------------------------------+
void AddFVG(const double top, const double bottom, const bool isBull, const datetime ts)
  {
   FVG_Data f;
   f.top       = top;
   f.bottom    = bottom;
   f.isBull    = isBull;
   f.timeStart = ts;
   g_objCounter++;
   f.boxName = OBJ_PREFIX + "FVG_" + (isBull ? "B_" : "S_") + (string)((long)ts) + "_" + (string)g_objCounter;
   color clr = isBull ? InpBullFVGColor : InpBearFVGColor;
   if(ObjectCreate(0, f.boxName, OBJ_RECTANGLE, 0, ts, top, TimeCurrent(), bottom))
     {
      ObjectSetInteger(0, f.boxName, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, f.boxName, OBJPROP_FILL, true);
      ObjectSetInteger(0, f.boxName, OBJPROP_BACK, true);
      ObjectSetInteger(0, f.boxName, OBJPROP_STYLE, STYLE_SOLID);
      ObjectSetInteger(0, f.boxName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, f.boxName, OBJPROP_HIDDEN, true);
     }
   int n = ArraySize(g_fvgs);
   ArrayResize(g_fvgs, n + 1);
   g_fvgs[n] = f;
   while(ArraySize(g_fvgs) > g_maxFVG)
     {
      ObjectDelete(0, g_fvgs[0].boxName);
      RemoveFVG(0);
     }
  }

//+------------------------------------------------------------------+
void GrayBox(const string name, const datetime t)
  {
   if(ObjectFind(0, name) < 0)
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrGray);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, name, OBJPROP_FILL, false);
   ObjectSetInteger(0, name, OBJPROP_TIME, 1, t);
  }

//+------------------------------------------------------------------+
void MitigateFVGs(const double hi, const double lo, const datetime t)
  {
   for(int i = ArraySize(g_fvgs) - 1; i >= 0; i--)
     {
      double mid = (g_fvgs[i].top + g_fvgs[i].bottom) / 2.0;
      bool mitigated = false;
      if(g_fvgs[i].isBull)
         mitigated = (InpMitigationMode == MITIGATION_50) ? (lo <= mid) : (lo <= g_fvgs[i].bottom);
      else
         mitigated = (InpMitigationMode == MITIGATION_50) ? (hi >= mid) : (hi >= g_fvgs[i].top);
      if(mitigated)
        {
         GrayBox(g_fvgs[i].boxName, t);
         RemoveFVG(i);
        }
     }
  }

//+------------------------------------------------------------------+
void ExtendBoxes(const datetime t)
  {
   int n = ArraySize(g_fvgs);
   for(int i = 0; i < n; i++)
      ObjectSetInteger(0, g_fvgs[i].boxName, OBJPROP_TIME, 1, t);
  }

//+------------------------------------------------------------------+
void DrawStructure(const bool bull, const bool choch, const datetime t1, const datetime t2, const double price)
  {
   g_objCounter++;
   string base = OBJ_PREFIX + "STR_" + (string)g_objCounter;
   color clr = bull ? InpBullFVGColor : InpBearFVGColor;
   string ln = base + "_L";
   if(ObjectCreate(0, ln, OBJ_TREND, 0, t1, price, t2, price))
     {
      ObjectSetInteger(0, ln, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, ln, OBJPROP_STYLE, choch ? STYLE_SOLID : STYLE_DASH);
      ObjectSetInteger(0, ln, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, ln, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, ln, OBJPROP_RAY_LEFT, false);
      ObjectSetInteger(0, ln, OBJPROP_BACK, true);
      ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, ln, OBJPROP_HIDDEN, true);
     }
   string tx = base + "_T";
   datetime tm = (datetime)(((long)t1 + (long)t2) / 2);
   if(ObjectCreate(0, tx, OBJ_TEXT, 0, tm, price))
     {
      ObjectSetString(0, tx, OBJPROP_TEXT, choch ? "CHoCH" : "BOS");
      ObjectSetInteger(0, tx, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, tx, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, tx, OBJPROP_ANCHOR, bull ? ANCHOR_LOWER : ANCHOR_UPPER);
      ObjectSetInteger(0, tx, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, tx, OBJPROP_HIDDEN, true);
     }
  }

//+------------------------------------------------------------------+
void ResetHTFState()
  {
   g_tr = 0;
   g_hasSH = false;
   g_hasSL = false;
   g_hBr = false;
   g_lBr = false;
   g_sH = 0.0;
   g_sL = 0.0;
   g_sHt = 0;
   g_sLt = 0;
   g_bullChoch = false;
   g_bullBos = false;
   g_bearChoch = false;
   g_bearBos = false;
   int n = ArraySize(g_fvgs);
   for(int i = 0; i < n; i++)
      ObjectDelete(0, g_fvgs[i].boxName);
   ArrayResize(g_fvgs, 0);
  }

//+------------------------------------------------------------------+
void ProcessHTFBar(const MqlRates &h[], const int cnt, const int s)
  {
   g_bullChoch = false;
   g_bullBos   = false;
   g_bearChoch = false;
   g_bearBos   = false;

   int len = InpHTFSwingLength;
   int c = s + 1 + len;
   if(s + 2 * len + 1 < cnt)
     {
      bool isPH = true;
      bool isPL = true;
      for(int k = 1; k <= len; k++)
        {
         if(!(h[c].high > h[c - k].high) || !(h[c].high > h[c + k].high))
            isPH = false;
         if(!(h[c].low < h[c - k].low) || !(h[c].low < h[c + k].low))
            isPL = false;
        }
      if(isPH)
        {
         g_sH = h[c].high;
         g_sHt = h[c].time;
         g_hasSH = true;
         g_hBr = false;
        }
      if(isPL)
        {
         g_sL = h[c].low;
         g_sLt = h[c].time;
         g_hasSL = true;
         g_lBr = false;
        }
     }

   if(s + 1 < cnt)
     {
      double cl = h[s + 1].close;
      if(!g_hBr && g_hasSH && cl > g_sH)
        {
         g_bullChoch = (g_tr == -1);
         g_bullBos   = !g_bullChoch;
         g_tr  = 1;
         g_hBr = true;
         DrawStructure(true, g_bullChoch, g_sHt, h[s + 1].time, g_sH);
        }
      if(!g_lBr && g_hasSL && cl < g_sL)
        {
         g_bearChoch = (g_tr == 1);
         g_bearBos   = !g_bearChoch;
         g_tr  = -1;
         g_lBr = true;
         DrawStructure(false, g_bearChoch, g_sLt, h[s + 1].time, g_sL);
        }
     }

   if(s + 3 < cnt)
     {
      if(h[s + 1].low > h[s + 3].high)
         AddFVG(h[s + 1].low, h[s + 3].high, true, h[s + 3].time);
      if(h[s + 1].high < h[s + 3].low)
         AddFVG(h[s + 3].low, h[s + 1].high, false, h[s + 3].time);
     }
  }

//+------------------------------------------------------------------+
bool WarmupHTF()
  {
   int len = InpHTFSwingLength;
   int need = MathMax(3, 2 * len + 1) + 2;
   MqlRates h[];
   ArraySetAsSeries(h, true);
   int cnt = CopyRates(_Symbol, InpHTFTimeframe, 0, 500, h);
   if(cnt < need)
      return(false);

   ResetHTFState();
   int startS = cnt - 1 - MathMax(3, 2 * len + 1);
   for(int s = startS; s >= 0; s--)
     {
      ProcessHTFBar(h, cnt, s);
      if(s >= 1)
         MitigateFVGs(h[s].high, h[s].low, h[s].time);
     }
   g_lastHTFTime = h[0].time;

   if(PeriodSeconds(_Period) < PeriodSeconds(InpHTFTimeframe))
     {
      MqlRates l[];
      ArraySetAsSeries(l, true);
      int lc = CopyRates(_Symbol, _Period, 0, 1000, l);
      for(int i = lc - 1; i >= 1; i--)
        {
         if(l[i].time >= h[0].time)
            MitigateFVGs(l[i].high, l[i].low, l[i].time);
        }
     }

   datetime b0 = iTime(_Symbol, _Period, 0);
   ExtendBoxes(b0 + PeriodSeconds(_Period));
   return(true);
  }

//+------------------------------------------------------------------+
bool IsOurPosition(const ulong ticket)
  {
   if(!PositionSelectByTicket(ticket))
      return(false);
   if(PositionGetString(POSITION_SYMBOL) != _Symbol)
      return(false);
   if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
      return(false);
   return(true);
  }

//+------------------------------------------------------------------+
int CountPositions(const int dir)
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(!IsOurPosition(t))
         continue;
      ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(dir == 1 && pt != POSITION_TYPE_BUY)
         continue;
      if(dir == -1 && pt != POSITION_TYPE_SELL)
         continue;
      n++;
     }
   return(n);
  }

//+------------------------------------------------------------------+
bool ClosePos(const ulong ticket, const double vol, const string cmt)
  {
   if(!PositionSelectByTicket(ticket))
      return(false);
   ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.position     = ticket;
   req.volume       = vol;
   req.magic        = InpMagicNumber;
   req.deviation    = InpSlippage;
   req.type_filling = GetFilling();
   req.comment      = cmt;
   if(pt == POSITION_TYPE_BUY)
     {
      req.type  = ORDER_TYPE_SELL;
      req.price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
     }
   else
     {
      req.type  = ORDER_TYPE_BUY;
      req.price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
     }
   if(!OrderSend(req, res))
     {
      Print("Close failed, ticket ", ticket, " retcode ", res.retcode, " err ", GetLastError());
      return(false);
     }
   return(RetOK(res.retcode));
  }

//+------------------------------------------------------------------+
int CloseAll(const int dir, const string cmt)
  {
   int closed = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(!IsOurPosition(t))
         continue;
      ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(dir == 1 && pt != POSITION_TYPE_BUY)
         continue;
      if(dir == -1 && pt != POSITION_TYPE_SELL)
         continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(ClosePos(t, vol, cmt))
         closed++;
     }
   return(closed);
  }

//+------------------------------------------------------------------+
bool ProcessBE(const ulong ticket, const bool tp1Closed, const MqlTick &tk)
  {
   if(!PositionSelectByTicket(ticket))
      return(false);
   ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   bool isLong = (pt == POSITION_TYPE_BUY);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double curSL     = PositionGetDouble(POSITION_SL);
   double curTP     = PositionGetDouble(POSITION_TP);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0)
      ts = _Point;
   double halfTick = ts * 0.5;
   bool beDone = isLong ? (curSL > 0.0 && curSL >= openPrice - halfTick)
                 : (curSL > 0.0 && curSL <= openPrice + halfTick);
   if(beDone)
      return(true);
   bool reached = (g_tp1Level > 0.0) && (isLong ? (tk.bid >= g_tp1Level) : (tk.ask <= g_tp1Level));
   if(!(reached || tp1Closed))
      return(false);
   double newSL = NormalizePrice(openPrice);
   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double freeze = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   double lvl = MathMax(stops, freeze);
   if(isLong && !(newSL < tk.bid - lvl))
      return(false);
   if(!isLong && !(newSL > tk.ask + lvl))
      return(false);
   if(g_trade.PositionModify(ticket, newSL, curTP) && RetOK(g_trade.ResultRetcode()))
     {
      Notify("TP1 reached -> SL moved to Breakeven at " + DoubleToString(newSL, _Digits) +
             " (ticket " + (string)ticket + ")");
      return(true);
     }
   Print("BE modify failed, ticket ", ticket, " retcode ", g_trade.ResultRetcode());
   return(false);
  }

//+------------------------------------------------------------------+
void ProcessNetting(const ulong ticket, const MqlTick &tk)
  {
   if(ticket == 0 || !PositionSelectByTicket(ticket))
      return;
   if(g_partialDone)
     {
      ProcessBE(ticket, true, tk);
      return;
     }
   if(g_tp1Level <= 0.0)
      return;
   ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   bool isLong = (pt == POSITION_TYPE_BUY);
   bool reached = isLong ? (tk.bid >= g_tp1Level) : (tk.ask <= g_tp1Level);
   if(!reached)
      return;
   double vol = PositionGetDouble(POSITION_VOLUME);
   double closeVol = NormalizeLot(vol / 2.0);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(closeVol >= minLot && closeVol < vol)
     {
      if(!ClosePos(ticket, closeVol, "SMC_TP1"))
         return;
      Notify("TP1 partial close " + DoubleToString(closeVol, 2) + " lots at " + DoubleToString(g_tp1Level, _Digits));
     }
   g_partialDone = true;
   SaveState();
   MqlTick nt;
   if(SymbolInfoTick(_Symbol, nt))
      ProcessBE(ticket, true, nt);
  }

//+------------------------------------------------------------------+
void ManagePositions()
  {
   int cnt = 0;
   ulong t1 = 0, t2 = 0, tn = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(!IsOurPosition(t))
         continue;
      cnt++;
      string cm = PositionGetString(POSITION_COMMENT);
      if(StringFind(cm, "SMC_TP1") == 0)
         t1 = t;
      else
         if(StringFind(cm, "SMC_TP2") == 0)
            t2 = t;
         else
            tn = t;
     }

   if(g_prevPosCount > 0 && cnt == 0)
     {
      Notify("All positions closed.");
      ClearState();
     }
   g_prevPosCount = cnt;
   if(cnt == 0)
      return;

   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk))
      return;

   if(g_isHedging)
     {
      if(t1 > 0)
        {
         if(!g_tp1Seen)
           {
            g_tp1Seen = true;
            SaveState();
           }
         if(PositionSelectByTicket(t1))
           {
            double tp = PositionGetDouble(POSITION_TP);
            if(tp > 0.0 && MathAbs(tp - g_tp1Level) > _Point * 0.5)
              {
               g_tp1Level = tp;
               SaveState();
              }
           }
        }
      if(t2 > 0)
         ProcessBE(t2, (t1 == 0 && g_tp1Seen), tk);
     }
   else
     {
      ulong tt = (tn > 0) ? tn : ((t2 > 0) ? t2 : t1);
      ProcessNetting(tt, tk);
     }
  }

//+------------------------------------------------------------------+
void OpenTrade(const bool isLong, const MqlRates &bar, const double atr)
  {
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
      return;

   double c = bar.close;
   double sl = 0.0, riskDist = 0.0, tp1 = 0.0, tp2 = 0.0;
   if(isLong)
     {
      sl = bar.low - (atr * InpSlAtrMult);
      riskDist = c - sl;
      if(riskDist <= 0.0)
         return;
      tp1 = c + (riskDist * InpTP1Ratio);
      tp2 = c + (riskDist * InpTP2Ratio);
     }
   else
     {
      sl = bar.high + (atr * InpSlAtrMult);
      riskDist = sl - c;
      if(riskDist <= 0.0)
         return;
      tp1 = c - (riskDist * InpTP1Ratio);
      tp2 = c - (riskDist * InpTP2Ratio);
     }

   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickValue <= 0.0)
      return;

   double equity    = AccountInfoDouble(ACCOUNT_EQUITY);
   double riskMoney = equity * (InpRiskPerTradePct / 100.0);
   double riskPerLot = riskDist / tickSize * tickValue;
   if(riskPerLot <= 0.0)
      return;
   double totalLot = riskMoney / riskPerLot;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double halfLot = NormalizeLot(totalLot / 2.0);
   if(halfLot < minLot)
     {
      Print("Calculated half lot ", DoubleToString(halfLot, 4), " below minimum, using min lot ", minLot);
      halfLot = NormalizeLot(minLot);
      if(halfLot < minLot)
         halfLot = minLot;
     }

   sl  = NormalizePrice(sl);
   tp1 = NormalizePrice(tp1);
   tp2 = NormalizePrice(tp2);

   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk))
      return;
   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

   if(isLong)
     {
      if(!(sl < tk.bid - stops) || !(tp1 > tk.bid + stops) || !(tp2 > tk.bid + stops))
        {
         Print("Long signal skipped: SL/TP invalid relative to current price.");
         return;
        }
     }
   else
     {
      if(!(sl > tk.ask + stops) || !(tp1 < tk.ask - stops) || !(tp2 < tk.ask - stops))
        {
         Print("Short signal skipped: SL/TP invalid relative to current price.");
         return;
        }
     }

   double fullVol = NormalizeLot(halfLot * 2.0);
   if(fullVol < minLot)
      fullVol = halfLot * 2.0;
   double margin = 0.0;
   ENUM_ORDER_TYPE ot = isLong ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(ot, _Symbol, fullVol, isLong ? tk.ask : tk.bid, margin))
     {
      if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
        {
         Print("Signal skipped: not enough free margin.");
         return;
        }
     }

   bool opened = false;
   string dirTxt = isLong ? "LONG" : "SHORT";
   if(g_isHedging)
     {
      bool ok1 = isLong ? g_trade.Buy(halfLot, _Symbol, tk.ask, sl, tp1, "SMC_TP1")
                 : g_trade.Sell(halfLot, _Symbol, tk.bid, sl, tp1, "SMC_TP1");
      ok1 = ok1 && RetOK(g_trade.ResultRetcode());
      if(!ok1)
         Print("Order SMC_TP1 failed, retcode ", g_trade.ResultRetcode());

      MqlTick tk2;
      if(!SymbolInfoTick(_Symbol, tk2))
         tk2 = tk;
      bool ok2 = isLong ? g_trade.Buy(halfLot, _Symbol, tk2.ask, sl, tp2, "SMC_TP2")
                 : g_trade.Sell(halfLot, _Symbol, tk2.bid, sl, tp2, "SMC_TP2");
      ok2 = ok2 && RetOK(g_trade.ResultRetcode());
      if(!ok2)
         Print("Order SMC_TP2 failed, retcode ", g_trade.ResultRetcode());
      opened = (ok1 || ok2);
      g_tp1Seen = ok1;
     }
   else
     {
      bool ok = isLong ? g_trade.Buy(fullVol, _Symbol, tk.ask, sl, tp2, "SMC_NET")
                : g_trade.Sell(fullVol, _Symbol, tk.bid, sl, tp2, "SMC_NET");
      ok = ok && RetOK(g_trade.ResultRetcode());
      if(!ok)
         Print("Netting order failed, retcode ", g_trade.ResultRetcode());
      opened = ok;
      g_tp1Seen = false;
     }

   if(opened)
     {
      g_tp1Level = tp1;
      g_partialDone = false;
      SaveState();
      g_prevPosCount = CountPositions(0);
      Notify("Entry " + dirTxt + " | Lots: 2 x " + DoubleToString(halfLot, 2) +
             " | SL: " + DoubleToString(sl, _Digits) +
             " | TP1: " + DoubleToString(tp1, _Digits) +
             " | TP2: " + DoubleToString(tp2, _Digits));
     }
  }

//+------------------------------------------------------------------+
void SetLabel(const string name, const string text, const color clr, const int y)
  {
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0))
         return;
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 10);
      ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

//+------------------------------------------------------------------+
void UpdateDashboard()
  {
   if(!InpShowDashboard)
     {
      ObjectsDeleteAll(0, OBJ_PREFIX + "HUD_");
      ChartRedraw();
      return;
     }
   string trTxt = "RANGE";
   color trClr = clrGray;
   if(g_tr == 1)
     {
      trTxt = "BULLISH";
      trClr = clrLime;
     }
   else
      if(g_tr == -1)
        {
         trTxt = "BEARISH";
         trClr = clrRed;
        }
   bool kz = IsInKillzone(TimeCurrent());
   SetLabel(OBJ_PREFIX + "HUD_0", "SMC FVG Sweep EA", clrWhite, 10);
   SetLabel(OBJ_PREFIX + "HUD_1", "HTF Trend: " + trTxt, trClr, 30);
   SetLabel(OBJ_PREFIX + "HUD_2", "Active FVGs: " + IntegerToString(ArraySize(g_fvgs)), clrWhite, 50);
   SetLabel(OBJ_PREFIX + "HUD_3", "Killzone: " + (kz ? "ACTIVE" : "OFF"), kz ? clrLime : clrGray, 70);
   SetLabel(OBJ_PREFIX + "HUD_4", "Account Risk %: " + DoubleToString(InpRiskPerTradePct, 2) + "%", clrWhite, 90);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpHTFSwingLength < 1 || InpSweepLookback < 1)
     {
      Print("Invalid parameters: swing length and sweep lookback must be >= 1.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpTP1Ratio <= 0.0 || InpTP2Ratio <= 0.0 || InpRiskPerTradePct <= 0.0)
     {
      Print("Invalid parameters: TP ratios and risk must be > 0.");
      return(INIT_PARAMETERS_INCORRECT);
     }

   g_maxFVG = MathMax(1, MathMin(30, InpMaxFVGCount));
   g_lonOk = ParseSession(InpLondonSession, g_lonStart, g_lonEnd);
   g_nyOk  = ParseSession(InpNYSession, g_nyStart, g_nyEnd);
   if(!g_lonOk)
      Print("Warning: cannot parse London session string: ", InpLondonSession);
   if(!g_nyOk)
      Print("Warning: cannot parse New York session string: ", InpNYSession);

   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(InpSlippage);
   g_trade.SetTypeFillingBySymbol(_Symbol);
   g_trade.SetMarginMode();

   g_isHedging = ((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   ObjectsDeleteAll(0, OBJ_PREFIX);
   ArrayResize(g_fvgs, 0);
   g_objCounter = 0;
   g_htfInit = false;
   g_lastHTFTime = 0;
   g_lastBarTime = 0;

   LoadState();
   g_prevPosCount = CountPositions(0);
   if(g_prevPosCount == 0)
      ClearState();

   g_htfInit = WarmupHTF();
   if(g_htfInit)
      g_lastBarTime = iTime(_Symbol, _Period, 0);

   UpdateDashboard();
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, OBJ_PREFIX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   ManagePositions();

   if(!g_htfInit)
     {
      g_htfInit = WarmupHTF();
      if(!g_htfInit)
         return;
      g_lastBarTime = iTime(_Symbol, _Period, 0);
      UpdateDashboard();
      return;
     }

   datetime bar0 = iTime(_Symbol, _Period, 0);
   if(bar0 == 0 || bar0 == g_lastBarTime)
      return;

   datetime htf0 = iTime(_Symbol, InpHTFTimeframe, 0);
   if(htf0 == 0)
      return;

   if(htf0 != g_lastHTFTime)
     {
      MqlRates h[];
      ArraySetAsSeries(h, true);
      int need = MathMax(3, 2 * InpHTFSwingLength + 1) + 1;
      int hc = CopyRates(_Symbol, InpHTFTimeframe, 0, need + 1, h);
      if(hc < need)
         return;
      ProcessHTFBar(h, hc, 0);
      g_lastHTFTime = htf0;

      if(InpExitOnHTFChoch)
        {
         if(g_bearChoch && CountPositions(1) > 0)
           {
            int n = CloseAll(1, "HTF CHoCH Exit");
            if(n > 0)
               Notify("HTF Bearish CHoCH -> closed " + IntegerToString(n) + " LONG position(s).");
           }
         if(g_bullChoch && CountPositions(-1) > 0)
           {
            int n = CloseAll(-1, "HTF CHoCH Exit");
            if(n > 0)
               Notify("HTF Bullish CHoCH -> closed " + IntegerToString(n) + " SHORT position(s).");
           }
        }
     }

   MqlRates r[];
   ArraySetAsSeries(r, true);
   int want = MathMax(InpSweepLookback + 3, 300);
   int rc = CopyRates(_Symbol, _Period, 0, want, r);
   if(rc < InpSweepLookback + 2 || rc < ATR_PERIOD + 3)
      return;
   g_lastBarTime = bar0;

   double atr = WilderATR(r, rc);
   bool inKZ = IsInKillzone(r[1].time);

   bool inBullFvg = false;
   bool inBearFvg = false;
   int nf = ArraySize(g_fvgs);
   for(int i = 0; i < nf; i++)
     {
      if(g_fvgs[i].isBull)
        {
         if(r[1].low <= g_fvgs[i].top && r[1].high >= g_fvgs[i].bottom)
            inBullFvg = true;
        }
      else
        {
         if(r[1].high >= g_fvgs[i].bottom && r[1].low <= g_fvgs[i].top)
            inBearFvg = true;
        }
     }

   MitigateFVGs(r[1].high, r[1].low, r[1].time);

   double lowestPrev  = r[2].low;
   double highestPrev = r[2].high;
   for(int i = 2; i <= 1 + InpSweepLookback; i++)
     {
      if(r[i].low < lowestPrev)
         lowestPrev = r[i].low;
      if(r[i].high > highestPrev)
         highestPrev = r[i].high;
     }

   bool sweepLow  = (r[1].low < lowestPrev) && (r[1].close > lowestPrev);
   bool sweepHigh = (r[1].high > highestPrev) && (r[1].close < highestPrev);

   bool bullDisp = (r[1].close > r[1].open) && ((r[1].close - r[1].open) >= atr * InpBodyFilterRatio);
   bool bearDisp = (r[1].close < r[1].open) && ((r[1].open - r[1].close) >= atr * InpBodyFilterRatio);

   bool longSignal  = (atr > 0.0) && (g_tr == 1) && inKZ && inBullFvg && sweepLow && bullDisp;
   bool shortSignal = (atr > 0.0) && (g_tr == -1) && inKZ && inBearFvg && sweepHigh && bearDisp;

   if(CountPositions(0) == 0)
     {
      if(longSignal)
         OpenTrade(true, r[1], atr);
      else
         if(shortSignal)
            OpenTrade(false, r[1], atr);
     }

   ExtendBoxes(bar0 + PeriodSeconds(_Period));
   UpdateDashboard();
  }
//+------------------------------------------------------------------+