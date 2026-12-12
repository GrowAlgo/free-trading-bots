//GrowRangeBreakoutLite
//+------------------------------------------------------------------+
//| Copyright 2026, Grow Algo                                      |
//| Telegram: @growalgobot | growalgo_news                           |
//+------------------------------------------------------------------+
#property copyright "Grow Algo"
#property link      "https://t.me/@growalgobot"
#property version   "1.00"

#include <Trade\Trade.mqh>

//--- enumerations
enum ENUM_RANGE_MODE
  {
   RANGE_TEMPORAL = 0,     // Temporal (Session)
   RANGE_MATHEMATICAL = 1  // Mathematical (Bar Count)
  };

enum ENUM_LOT_TYPE
  {
   LOT_FIXED = 0,               // Fixed Lot
   LOT_AUTO_RISK_PERCENT = 1    // Auto Risk Percent
  };

enum ENUM_SL_MODE
  {
   SL_POINTS = 0,          // Fixed Points
   SL_RANGE_PERCENT = 1,   // Range Percent
   SL_MONEY_USD = 2,       // Money (Account Currency)
   SL_CANDLE_EXTREMA = 3   // Candle Extrema
  };

enum ENUM_TP_MODE
  {
   TP_RISK_REWARD = 0,     // Risk Reward Ratio
   TP_FIXED_POINTS = 1     // Fixed Points
  };

//--- inputs
input string          Section_Range        = "=== RANGE ===";        // ----------
input ENUM_RANGE_MODE Range_Mode           = RANGE_TEMPORAL;         // Range Mode
input string          Range_Start_Time     = "01:00";                // Range Start Time (HH:MM, server)
input string          Range_End_Time       = "08:00";                // Range End Time (HH:MM, server)
input int             Math_Bar_Count       = 12;                     // Mathematical: First N Bars Of Day
input int             Min_Range_Points     = 150;                    // Min Range Size (Points)
input int             Max_Range_Points     = 2500;                   // Max Range Size (Points, 0 = off)
input bool            Daily_Trade_Limit    = true;                   // Max 1 Buy and 1 Sell Per Day

input string          Section_Lot          = "=== LOT ===";          // ----------
input ENUM_LOT_TYPE   Lot_Type             = LOT_FIXED;              // Lot Type
input double          Lot_Size             = 0.1;                    // Fixed Lot Size
input double          Risk_Percent         = 1.0;                    // Risk Percent Of Balance

input string          Section_SL           = "=== STOP LOSS ===";    // ----------
input ENUM_SL_MODE    SL_Mode              = SL_POINTS;              // Stop Loss Mode
input int             SL_Points            = 300;                    // SL Fixed Points
input double          SL_Range_Pct         = 50.0;                   // SL Range Percent
input double          SL_Risk_USD          = 100.0;                  // SL Risk Money (uses Lot_Size)
input int             SL_Lookback_Bars     = 5;                      // SL Lookback Bars

input string          Section_TP           = "=== TAKE PROFIT ==="; // ----------
input ENUM_TP_MODE    TP_Mode              = TP_RISK_REWARD;         // Take Profit Mode
input double          TP_RR_Ratio          = 2.0;                    // TP Risk/Reward Ratio
input int             TP_Fixed_Points      = 600;                    // TP Fixed Points

input string          Section_Exit         = "=== EXIT ===";         // ----------
input bool            Close_At_End_Of_Day  = true;                   // Close All At Hard Exit Time
input string          Hard_Exit_Time       = "23:45";                // Hard Exit Time (HH:MM, server)

input string          Section_Gen          = "=== GENERAL ===";      // ----------
input long            Magic_Number         = 101024;                 // Magic Number
input int             Slippage_Points      = 30;                     // Slippage (Points)
input string          Trade_Comment        = "GrowRangeBreakout";    // Trade Comment

input string          Section_Vis          = "=== VISUAL ===";       // ----------
input bool            Show_Objects         = true;                   // Draw Range Box / Levels / Arrows
input bool            Show_Dashboard       = true;                   // Show Dashboard
input color           Box_Fill_Color       = C'45,55,75';            // Range Box Fill Color
input color           Box_Border_Color     = clrSteelBlue;           // Range Box Border Color
input color           Breakout_High_Color  = clrDodgerBlue;          // Breakout High Line Color
input color           Breakout_Low_Color   = clrOrangeRed;            // Breakout Low Line Color
input color           SL_Line_Color        = clrCrimson;             // SL Line Color
input color           TP_Line_Color        = clrLimeGreen;           // TP Line Color

//--- constants
#define GRBL_PREFIX "GRBL_"

//--- globals
CTrade   g_trade;
datetime g_dayStart      = 0;
datetime g_lastBarTime   = 0;
datetime g_rangeStart    = 0;
datetime g_rangeEnd      = 0;
double   g_rangeHigh     = 0.0;
double   g_rangeLow      = 0.0;
bool     g_rangeReady    = false;
bool     g_rangeValid    = false;
bool     g_buyDone       = false;
bool     g_sellDone      = false;
int      g_startSecs     = 0;
int      g_endSecs       = 0;
int      g_exitSecs      = 0;
int      g_lotDigits     = 2;
uint     g_lastDashTick  = 0;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
bool ParseHHMM(const string text, int &secs)
  {
   string t = text;
   StringTrimLeft(t);
   StringTrimRight(t);
   string parts[];
   ushort sep = ':';
   int n = StringSplit(t, sep, parts);
   if(n < 2)
      return false;
   int h = (int)StringToInteger(parts[0]);
   int m = (int)StringToInteger(parts[1]);
   if(h < 0 || h > 23 || m < 0 || m > 59)
      return false;
   secs = h * 3600 + m * 60;
   return true;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
datetime GetDayStart(const datetime t)
  {
   MqlDateTime d;
   TimeToStruct(t, d);
   d.hour = 0;
   d.min  = 0;
   d.sec  = 0;
   return StructToTime(d);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
string DayTag()
  {
   return TimeToString(g_dayStart, TIME_DATE);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
double NormPrice(const double price)
  {
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickSize > 0.0)
      return NormalizeDouble(MathRound(price / tickSize) * tickSize, _Digits);
   return NormalizeDouble(price, _Digits);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
double NormalizeLot(const double lot)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0.0)
      step = 0.01;
   double v = MathFloor(lot / step + 1e-9) * step;
   if(v > maxL)
      v = MathFloor(maxL / step + 1e-9) * step;
   if(v < minL - 1e-12)
      return 0.0;
   return NormalizeDouble(v, g_lotDigits);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
string SLModeText()
  {
   switch(SL_Mode)
     {
      case SL_POINTS:
         return "Fixed Points";
      case SL_RANGE_PERCENT:
         return "Range Percent";
      case SL_MONEY_USD:
         return "Money";
      case SL_CANDLE_EXTREMA:
         return "Candle Extrema";
     }
   return "Unknown";
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
int CountPositions(const int dir)
  {
   int cnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic_Number)
         continue;
      ENUM_POSITION_TYPE pt = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(dir == 0 && pt != POSITION_TYPE_BUY)
         continue;
      if(dir == 1 && pt != POSITION_TYPE_SELL)
         continue;
      cnt++;
     }
   return cnt;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CloseAllPositions()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic_Number)
         continue;
      if(!g_trade.PositionClose(tk))
         PrintFormat("Hard exit: failed to close #%I64u, retcode=%u", tk, g_trade.ResultRetcode());
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
double GetTodayPnL()
  {
   double total = 0.0;
   if(HistorySelect(g_dayStart, TimeCurrent() + 86400))
     {
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
        {
         ulong tk = HistoryDealGetTicket(i);
         if(tk == 0)
            continue;
         if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol)
            continue;
         if(HistoryDealGetInteger(tk, DEAL_MAGIC) != Magic_Number)
            continue;
         ENUM_DEAL_TYPE dt = (ENUM_DEAL_TYPE)HistoryDealGetInteger(tk, DEAL_TYPE);
         if(dt != DEAL_TYPE_BUY && dt != DEAL_TYPE_SELL)
            continue;
         total += HistoryDealGetDouble(tk, DEAL_PROFIT)
                  + HistoryDealGetDouble(tk, DEAL_SWAP)
                  + HistoryDealGetDouble(tk, DEAL_COMMISSION)
                  + HistoryDealGetDouble(tk, DEAL_FEE);
        }
     }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != Magic_Number)
         continue;
      total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return total;
  }

//+------------------------------------------------------------------+
//| Drawing                                                          |
//+------------------------------------------------------------------+
void DrawLevel(const string name, const datetime t1, const datetime t2,
               const double price, const color clr, const string text)
  {
   if(!Show_Objects)
      return;
   if(ObjectFind(0, name) >= 0)
      ObjectDelete(0, name);
   if(!ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, text + " " + DoubleToString(price, _Digits));
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void DrawRangeObjects()
  {
   if(!Show_Objects)
      return;
   string tag = DayTag();
   string boxName = GRBL_PREFIX + "Box_" + tag;
   if(ObjectFind(0, boxName) >= 0)
      ObjectDelete(0, boxName);
   if(ObjectCreate(0, boxName, OBJ_RECTANGLE, 0, g_rangeStart, g_rangeHigh, g_rangeEnd, g_rangeLow))
     {
      ObjectSetInteger(0, boxName, OBJPROP_COLOR, Box_Border_Color);
      ObjectSetInteger(0, boxName, OBJPROP_FILL, true);
      ObjectSetInteger(0, boxName, OBJPROP_BACK, true);
      ObjectSetInteger(0, boxName, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, boxName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, boxName, OBJPROP_HIDDEN, true);
      ObjectSetString(0, boxName, OBJPROP_TOOLTIP, "Range High/Low");
     }
// fill color overrides border color when OBJPROP_FILL is true, so use fill color for the box body
   ObjectSetInteger(0, boxName, OBJPROP_COLOR, Box_Fill_Color);

// border outline using four thin lines
   string bTop = GRBL_PREFIX + "BoxTop_" + tag;
   string bBot = GRBL_PREFIX + "BoxBot_" + tag;
   DrawLevel(bTop, g_rangeStart, g_rangeEnd, g_rangeHigh, Box_Border_Color, "Range High");
   DrawLevel(bBot, g_rangeStart, g_rangeEnd, g_rangeLow, Box_Border_Color, "Range Low");
   ObjectSetInteger(0, bTop, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, bBot, OBJPROP_STYLE, STYLE_SOLID);

   datetime dayEnd = g_dayStart + 86400;
   DrawLevel(GRBL_PREFIX + "BrkHigh_" + tag, g_rangeEnd, dayEnd, g_rangeHigh, Breakout_High_Color, "Breakout High");
   DrawLevel(GRBL_PREFIX + "BrkLow_" + tag, g_rangeEnd, dayEnd, g_rangeLow, Breakout_Low_Color, "Breakout Low");
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void DrawSignalArrow(const bool isBuy, const datetime t, const double price)
  {
   if(!Show_Objects)
      return;
   string name = GRBL_PREFIX + (isBuy ? "BuyArrow_" : "SellArrow_") + TimeToString(t, TIME_DATE | TIME_MINUTES);
   if(ObjectFind(0, name) >= 0)
      ObjectDelete(0, name);
   ENUM_OBJECT type = isBuy ? OBJ_ARROW_BUY : OBJ_ARROW_SELL;
   if(!ObjectCreate(0, name, type, 0, t, price))
      return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, isBuy ? Breakout_High_Color : Breakout_Low_Color);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void DrawTradeLevels(const bool isBuy, const double sl, const double tp)
  {
   if(!Show_Objects)
      return;
   datetime t1 = TimeCurrent();
   datetime t2 = g_dayStart + 86400;
   string suffix = (isBuy ? "Buy_" : "Sell_") + DayTag();
   DrawLevel(GRBL_PREFIX + "SL_" + suffix, t1, t2, sl, SL_Line_Color, "Target SL");
   if(tp > 0.0)
      DrawLevel(GRBL_PREFIX + "TP_" + suffix, t1, t2, tp, TP_Line_Color, "Target TP");
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void SetLabel(const string name, const string text, const int y, const color clr)
  {
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0))
         return;
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 18);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void UpdateDashboard(const bool force)
  {
   if(!Show_Dashboard)
      return;
   uint tc = GetTickCount();
   if(!force && (uint)(tc - g_lastDashTick) < 1000)
      return;
   g_lastDashTick = tc;

   string panel = GRBL_PREFIX + "Panel";
   if(ObjectFind(0, panel) < 0)
     {
      if(ObjectCreate(0, panel, OBJ_RECTANGLE_LABEL, 0, 0, 0))
        {
         ObjectSetInteger(0, panel, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, panel, OBJPROP_XDISTANCE, 10);
         ObjectSetInteger(0, panel, OBJPROP_YDISTANCE, 20);
         ObjectSetInteger(0, panel, OBJPROP_XSIZE, 290);
         ObjectSetInteger(0, panel, OBJPROP_YSIZE, 90);
         ObjectSetInteger(0, panel, OBJPROP_BGCOLOR, C'20,24,32');
         ObjectSetInteger(0, panel, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, panel, OBJPROP_COLOR, clrDimGray);
         ObjectSetInteger(0, panel, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, panel, OBJPROP_HIDDEN, true);
        }
     }

   string rangeText;
   if(!g_rangeReady)
      rangeText = "Range Size: waiting...";
   else
     {
      double pts = (g_rangeHigh - g_rangeLow) / _Point;
      rangeText = "Range Size: " + DoubleToString(pts, 0) + " pts" + (g_rangeValid ? "" : " (filtered)");
     }
   double pnl = GetTodayPnL();
   color pnlClr = (pnl >= 0.0) ? clrLimeGreen : clrTomato;

   SetLabel(GRBL_PREFIX + "L0", "GROW RANGE BREAKOUT LITE", 26, clrWhite);
   SetLabel(GRBL_PREFIX + "L1", rangeText, 44, clrSilver);
   SetLabel(GRBL_PREFIX + "L2", "SL Mode: " + SLModeText(), 62, clrSilver);
   SetLabel(GRBL_PREFIX + "L3", "Today PnL: " + DoubleToString(pnl, 2) + " " + AccountInfoString(ACCOUNT_CURRENCY), 80, pnlClr);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Day / Range logic                                                |
//+------------------------------------------------------------------+
void ResetDay(const datetime newDayStart)
  {
   g_dayStart    = newDayStart;
   g_rangeReady  = false;
   g_rangeValid  = false;
   g_rangeHigh   = 0.0;
   g_rangeLow    = 0.0;
   g_rangeStart  = 0;
   g_rangeEnd    = 0;
   g_buyDone     = false;
   g_sellDone    = false;

// restore today's direction flags (EA restart protection)
   if(HistorySelect(g_dayStart, TimeCurrent() + 86400))
     {
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
        {
         ulong tk = HistoryDealGetTicket(i);
         if(tk == 0)
            continue;
         if(HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol)
            continue;
         if(HistoryDealGetInteger(tk, DEAL_MAGIC) != Magic_Number)
            continue;
         if((ENUM_DEAL_ENTRY)HistoryDealGetInteger(tk, DEAL_ENTRY) != DEAL_ENTRY_IN)
            continue;
         ENUM_DEAL_TYPE dt = (ENUM_DEAL_TYPE)HistoryDealGetInteger(tk, DEAL_TYPE);
         if(dt == DEAL_TYPE_BUY)
            g_buyDone = true;
         if(dt == DEAL_TYPE_SELL)
            g_sellDone = true;
        }
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void TryBuildRange()
  {
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   datetime now = TimeCurrent();

   if(Range_Mode == RANGE_TEMPORAL)
     {
      datetime st = g_dayStart + g_startSecs;
      datetime en = g_dayStart + g_endSecs;
      if(g_endSecs <= g_startSecs)
         st -= 86400;
      if(now < en)
         return;
      int n = CopyRates(_Symbol, _Period, st, en - 1, rates);
      if(n <= 0)
         return;
      double hi = rates[0].high;
      double lo = rates[0].low;
      for(int i = 1; i < n; i++)
        {
         if(rates[i].high > hi)
            hi = rates[i].high;
         if(rates[i].low < lo)
            lo = rates[i].low;
        }
      g_rangeHigh  = hi;
      g_rangeLow   = lo;
      g_rangeStart = st;
      g_rangeEnd   = en;
     }
   else
     {
      int n = CopyRates(_Symbol, _Period, g_dayStart, now, rates);
      if(n < Math_Bar_Count)
         return;
      datetime endT = rates[Math_Bar_Count - 1].time + (datetime)PeriodSeconds(_Period);
      if(now < endT)
         return;
      double hi = rates[0].high;
      double lo = rates[0].low;
      for(int i = 1; i < Math_Bar_Count; i++)
        {
         if(rates[i].high > hi)
            hi = rates[i].high;
         if(rates[i].low < lo)
            lo = rates[i].low;
        }
      g_rangeHigh  = hi;
      g_rangeLow   = lo;
      g_rangeStart = rates[0].time;
      g_rangeEnd   = endT;
     }

   g_rangeHigh = NormalizeDouble(g_rangeHigh, _Digits);
   g_rangeLow  = NormalizeDouble(g_rangeLow, _Digits);
   g_rangeReady = true;

   double sizePts = (g_rangeHigh - g_rangeLow) / _Point;
   g_rangeValid = (g_rangeHigh > g_rangeLow);
   if(g_rangeValid && sizePts < (double)Min_Range_Points)
      g_rangeValid = false;
   if(g_rangeValid && Max_Range_Points > 0 && sizePts > (double)Max_Range_Points)
      g_rangeValid = false;

   if(!g_rangeValid)
      PrintFormat("Range filtered out: size %.0f points (min %d, max %d)", sizePts, Min_Range_Points, Max_Range_Points);

   DrawRangeObjects();
   UpdateDashboard(true);
  }

//+------------------------------------------------------------------+
//| Trade construction                                               |
//+------------------------------------------------------------------+
bool BuildTrade(const bool isBuy, double &price, double &sl, double &tp, double &lot)
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return false;
   if(tick.ask <= 0.0 || tick.bid <= 0.0)
      return false;

   price = isBuy ? tick.ask : tick.bid;

   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickValue <= 0.0)
      return false;

   double height = g_rangeHigh - g_rangeLow;
   double slDist = 0.0;
   double lotFixed = NormalizeLot(Lot_Size);

   switch(SL_Mode)
     {
      case SL_POINTS:
        {
         slDist = (double)SL_Points * _Point;
         break;
        }
      case SL_RANGE_PERCENT:
        {
         double slPrice = isBuy ? (g_rangeHigh - height * SL_Range_Pct / 100.0)
                          : (g_rangeLow + height * SL_Range_Pct / 100.0);
         slDist = isBuy ? (price - slPrice) : (slPrice - price);
         break;
        }
      case SL_MONEY_USD:
        {
         // Money mode always uses Lot_Size to derive the stop distance
         if(lotFixed <= 0.0)
            return false;
         slDist = SL_Risk_USD / (lotFixed * tickValue / tickSize);
         break;
        }
      case SL_CANDLE_EXTREMA:
        {
         int idx = -1;
         double slPrice = 0.0;
         if(isBuy)
           {
            idx = iLowest(_Symbol, _Period, MODE_LOW, SL_Lookback_Bars, 1);
            if(idx < 0)
               return false;
            slPrice = iLow(_Symbol, _Period, idx);
            slDist = price - slPrice;
           }
         else
           {
            idx = iHighest(_Symbol, _Period, MODE_HIGH, SL_Lookback_Bars, 1);
            if(idx < 0)
               return false;
            slPrice = iHigh(_Symbol, _Period, idx);
            slDist = slPrice - price;
           }
         break;
        }
     }

   if(slDist <= 0.0)
      return false;

// minimum distance (stops level / freeze level + spread)
   long stopsLvl  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freezeLvl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double minDist = (double)MathMax(stopsLvl, freezeLvl) * _Point + (tick.ask - tick.bid) + _Point;
   if(slDist < minDist)
      slDist = minDist;

   sl = NormPrice(isBuy ? (price - slDist) : (price + slDist));
   double realSlDist = MathAbs(price - sl);
   if(realSlDist <= 0.0)
      return false;

// take profit
   double tpDist = 0.0;
   if(TP_Mode == TP_RISK_REWARD)
      tpDist = realSlDist * TP_RR_Ratio;
   else
      tpDist = (double)TP_Fixed_Points * _Point;

   tp = 0.0;
   if(tpDist > 0.0)
     {
      if(tpDist < minDist)
         tpDist = minDist;
      tp = NormPrice(isBuy ? (price + tpDist) : (price - tpDist));
     }

// lot size
   if(Lot_Type == LOT_FIXED || SL_Mode == SL_MONEY_USD)
      lot = lotFixed;
   else
     {
      double riskMoney  = AccountInfoDouble(ACCOUNT_BALANCE) * Risk_Percent / 100.0;
      double lossPerLot = realSlDist / tickSize * tickValue;
      if(lossPerLot <= 0.0)
         return false;
      lot = NormalizeLot(riskMoney / lossPerLot);
     }

   if(lot <= 0.0)
     {
      Print("Calculated lot is below minimum volume. Trade skipped.");
      return false;
     }

// margin check
   double margin = 0.0;
   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(ot, _Symbol, lot, price, margin))
     {
      if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
        {
         Print("Not enough free margin. Trade skipped.");
         return false;
        }
     }

   price = NormalizeDouble(price, _Digits);
   return true;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
bool AllowDirection(const bool isBuy)
  {
   if(Daily_Trade_Limit)
     {
      if(isBuy && g_buyDone)
         return false;
      if(!isBuy && g_sellDone)
         return false;
     }
   if(CountPositions(isBuy ? 0 : 1) > 0)
      return false;
   return true;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void OpenTrade(const bool isBuy, const datetime signalBarTime)
  {
   double price = 0.0, sl = 0.0, tp = 0.0, lot = 0.0;

   double offset = MathMax(g_rangeHigh - g_rangeLow, 10.0 * _Point) * 0.1;
   if(isBuy)
      DrawSignalArrow(true, signalBarTime, iLow(_Symbol, _Period, 1) - offset);
   else
      DrawSignalArrow(false, signalBarTime, iHigh(_Symbol, _Period, 1) + offset);

   if(!BuildTrade(isBuy, price, sl, tp, lot))
     {
      Print("Trade construction failed, signal skipped.");
      return;
     }

   bool ok = false;
   if(isBuy)
      ok = g_trade.Buy(lot, _Symbol, 0.0, sl, tp, Trade_Comment);
   else
      ok = g_trade.Sell(lot, _Symbol, 0.0, sl, tp, Trade_Comment);

   uint rc = g_trade.ResultRetcode();
   if(ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED || rc == TRADE_RETCODE_DONE_PARTIAL))
     {
      if(isBuy)
         g_buyDone = true;
      else
         g_sellDone = true;
      DrawTradeLevels(isBuy, sl, tp);
      PrintFormat("%s opened: lot=%.2f price=%s sl=%s tp=%s", isBuy ? "BUY" : "SELL", lot,
                  DoubleToString(price, _Digits), DoubleToString(sl, _Digits), DoubleToString(tp, _Digits));
     }
   else
      PrintFormat("Order failed. retcode=%u (%s)", rc, g_trade.ResultRetcodeDescription());
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CheckSignals()
  {
   datetime t1 = iTime(_Symbol, _Period, 1);
   double c1 = iClose(_Symbol, _Period, 1);
   double c2 = iClose(_Symbol, _Period, 2);
   if(t1 <= 0 || c1 <= 0.0 || c2 <= 0.0)
      return;
   if(t1 < g_rangeEnd)
      return;

   bool buySignal  = (c1 > g_rangeHigh && c2 <= g_rangeHigh);
   bool sellSignal = (c1 < g_rangeLow && c2 >= g_rangeLow);

   if(buySignal && AllowDirection(true))
      OpenTrade(true, t1);
   else
      if(sellSignal && AllowDirection(false))
         OpenTrade(false, t1);
  }

//+------------------------------------------------------------------+
//| Expert events                                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(Range_Mode == RANGE_TEMPORAL)
     {
      if(!ParseHHMM(Range_Start_Time, g_startSecs) || !ParseHHMM(Range_End_Time, g_endSecs))
        {
         Print("Invalid Range_Start_Time / Range_End_Time. Use HH:MM format.");
         return INIT_PARAMETERS_INCORRECT;
        }
      if(g_startSecs == g_endSecs)
        {
         Print("Range_Start_Time and Range_End_Time must differ.");
         return INIT_PARAMETERS_INCORRECT;
        }
     }
   if(!ParseHHMM(Hard_Exit_Time, g_exitSecs))
     {
      Print("Invalid Hard_Exit_Time. Use HH:MM format.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(Math_Bar_Count < 1 || SL_Lookback_Bars < 1)
     {
      Print("Math_Bar_Count and SL_Lookback_Bars must be >= 1.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(Lot_Size <= 0.0 || Risk_Percent <= 0.0 || TP_RR_Ratio < 0.0 || SL_Points < 0 || TP_Fixed_Points < 0)
     {
      Print("Invalid lot / risk / SL / TP parameters.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(SL_Mode == SL_RANGE_PERCENT && SL_Range_Pct <= 0.0)
     {
      Print("SL_Range_Pct must be > 0.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(SL_Mode == SL_MONEY_USD && SL_Risk_USD <= 0.0)
     {
      Print("SL_Risk_USD must be > 0.");
      return INIT_PARAMETERS_INCORRECT;
     }

// lot digits from volume step
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0)
      step = 0.01;
   int d = 0;
   double s = step;
   while(d < 8 && MathAbs(s - MathRound(s)) > 1e-8)
     {
      s *= 10.0;
      d++;
     }
   g_lotDigits = d;

   g_trade.SetExpertMagicNumber((ulong)Magic_Number);
   g_trade.SetDeviationInPoints((ulong)Slippage_Points);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_dayStart    = 0;
   g_lastBarTime = 0;
   g_rangeReady  = false;
   g_rangeValid  = false;

   UpdateDashboard(true);
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, GRBL_PREFIX);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void OnTick()
  {
   datetime now = TimeCurrent();
   datetime ds  = GetDayStart(now);
   if(ds != g_dayStart)
      ResetDay(ds);

   int nowSec = (int)(now - ds);
   bool exitTime = (Close_At_End_Of_Day && nowSec >= g_exitSecs);
   if(exitTime && CountPositions(-1) > 0)
      CloseAllPositions();

   datetime barTime = iTime(_Symbol, _Period, 0);
   if(barTime > 0 && barTime != g_lastBarTime)
     {
      g_lastBarTime = barTime;
      if(!g_rangeReady)
         TryBuildRange();
      if(g_rangeReady && g_rangeValid && !exitTime)
         CheckSignals();
     }

   UpdateDashboard(false);
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
