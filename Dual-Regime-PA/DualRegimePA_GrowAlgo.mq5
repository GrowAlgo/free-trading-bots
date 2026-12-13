//DualRegimePA
//+------------------------------------------------------------------+
//| Copyright 2026, Grow Algo                                      |
//| Telegram: @growalgobot | growalgo_news                           |
//+------------------------------------------------------------------+
#property copyright "Grow Algo"
#property link      "https://t.me/growalgobot"
#property version   "1.00"

#include <Trade/Trade.mqh>

enum ENUM_TP_MODE
  {
   TP_FIXED_RR = 0,   // Fixed Risk-to-Reward
   TP_SMA_LINE = 1    // Target SMA Line (reversal trades)
  };

// Asset & Magic
input string       InpSymbol             = "";            // Custom Asset (Empty = Current Chart)
input ulong        InpMagicNumber        = 778899;        // Magic Number
input ulong        InpDeviation          = 10;            // Max Slippage in Points

// Regime Filters
input bool         InpEnableTrendMode    = true;          // Enable Trend-Following
input bool         InpEnableReversalMode = true;          // Enable Mean-Reversion
input int          InpSMA_Period         = 50;            // Baseline SMA Period
input int          InpATR_Period         = 14;            // ATR Period
input double       InpExhaustionMult     = 2.5;           // Reversal ATR Multiplier

// Pattern Toggles
input bool         InpUse_PinBar         = true;          // Use Pin Bar
input bool         InpUse_Engulfing      = true;          // Use Engulfing
input bool         InpUse_PPR            = true;          // Use Pivot Point Reversal
input bool         InpUse_Fakey          = true;          // Use Fakey
input bool         InpUse_Tweezers       = true;          // Use Tweezers/Railway Tracks

// Money Management
input double       InpFixedLot           = 0.1;           // Fixed Lot Size
input bool         InpUseRiskPercent     = false;         // Use Risk % of Equity
input double       InpRiskPercent        = 1.0;           // Risk %
input ENUM_TP_MODE InpTPMode             = TP_FIXED_RR;   // Take Profit Mode
input double       InpRR_Ratio           = 2.0;           // Risk-to-Reward Ratio
input int          InpSLBuffer           = 20;            // SL Buffer (in Points)
input bool         InpUseBreakeven       = true;          // Move SL to Breakeven at 1R

CTrade   trade;
string   g_symbol        = "";
int      g_digits        = 0;
double   g_point         = 0.0;
int      g_hSMA          = INVALID_HANDLE;
int      g_hATR          = INVALID_HANDLE;
datetime g_prevBarTime   = 0;

const string COMMENT_TREND    = "DRPA_TRD";
const string COMMENT_REVERSAL = "DRPA_REV";

//+------------------------------------------------------------------+
int OnInit()
  {
   g_symbol = (InpSymbol == "") ? _Symbol : InpSymbol;

   if(!SymbolSelect(g_symbol, true))
     {
      Print("DualRegimePA: cannot select symbol ", g_symbol);
      return(INIT_FAILED);
     }

   if(InpSMA_Period < 1 || InpATR_Period < 1 || InpExhaustionMult <= 0.0 ||
      InpRR_Ratio <= 0.0 || InpSLBuffer < 0 || InpFixedLot <= 0.0 ||
      InpRiskPercent <= 0.0)
     {
      Print("DualRegimePA: invalid input parameters");
      return(INIT_PARAMETERS_INCORRECT);
     }

   g_digits = (int)SymbolInfoInteger(g_symbol, SYMBOL_DIGITS);
   g_point  = SymbolInfoDouble(g_symbol, SYMBOL_POINT);
   if(g_point <= 0.0)
      return(INIT_FAILED);

   g_hSMA = iMA(g_symbol, PERIOD_CURRENT, InpSMA_Period, 0, MODE_SMA, PRICE_CLOSE);
   g_hATR = iATR(g_symbol, PERIOD_CURRENT, InpATR_Period);
   if(g_hSMA == INVALID_HANDLE || g_hATR == INVALID_HANDLE)
     {
      Print("DualRegimePA: indicator handle error");
      return(INIT_FAILED);
     }

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpDeviation);
   trade.SetTypeFillingBySymbol(g_symbol);

   g_prevBarTime = iTime(g_symbol, PERIOD_CURRENT, 0);

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_hSMA != INVALID_HANDLE)
      IndicatorRelease(g_hSMA);
   if(g_hATR != INVALID_HANDLE)
      IndicatorRelease(g_hATR);
  }

//+------------------------------------------------------------------+
bool HasPosition()
  {
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
         continue;
      return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
double NormalizeLot(double lot)
  {
   double step = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0.0)
      step = 0.01;

   lot = MathFloor(lot / step + 1e-8) * step;
   if(lot < minL)
      lot = minL;
   if(lot > maxL)
      lot = maxL;

   int    d = 0;
   double s = step;
   while(d < 8 && MathAbs(s - MathRound(s)) > 1e-8)
     {
      s *= 10.0;
      d++;
     }
   return(NormalizeDouble(lot, d));
  }

//+------------------------------------------------------------------+
double CalcLot(double slDistance)
  {
   if(!InpUseRiskPercent)
      return(NormalizeLot(InpFixedLot));

   double tickValue = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(g_symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickValue <= 0.0 || tickSize <= 0.0 || slDistance <= 0.0)
      return(0.0);

   double riskMoney  = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiskPercent / 100.0;
   double lossPerLot = slDistance / tickSize * tickValue;
   if(lossPerLot <= 0.0)
      return(0.0);

   double rawLot = riskMoney / lossPerLot;
   double minL   = SymbolInfoDouble(g_symbol, SYMBOL_VOLUME_MIN);
   if(rawLot < minL)
      return(0.0);

   return(NormalizeLot(rawLot));
  }

//+------------------------------------------------------------------+
//| Pattern detection (r[] is series: 1 = last closed bar)           |
//+------------------------------------------------------------------+
bool DetectBull(const MqlRates &r[], const double atr, double &ext)
  {
   bool found = false;
   ext = DBL_MAX;

   double range1 = r[1].high - r[1].low;
   double body1  = MathAbs(r[1].close - r[1].open);
   double body2  = MathAbs(r[2].close - r[2].open);

   // Pin Bar
   if(InpUse_PinBar && range1 > 0.0)
     {
      double lowerWick = MathMin(r[1].open, r[1].close) - r[1].low;
      if(lowerWick >= 0.65 * range1 &&
         body1 <= 0.30 * range1 &&
         r[1].close >= r[1].low + range1 * 2.0 / 3.0)
        {
         found = true;
         ext = MathMin(ext, r[1].low);
        }
     }

   // Engulfing
   if(InpUse_Engulfing)
     {
      if(r[1].close > r[1].open && r[2].close < r[2].open &&
         r[1].open <= r[2].close && r[1].close > r[2].open)
        {
         found = true;
         ext = MathMin(ext, MathMin(r[1].low, r[2].low));
        }
     }

   // PPR
   if(InpUse_PPR)
     {
      if(r[2].low < r[3].low && r[1].low < r[2].low && r[1].close > r[2].high)
        {
         found = true;
         ext = MathMin(ext, r[1].low);
        }
     }

   // Fakey (false break of inside bar low)
   if(InpUse_Fakey)
     {
      bool inside = (r[2].high < r[3].high && r[2].low > r[3].low);
      if(inside &&
         r[1].low < r[2].low &&
         r[1].high <= r[2].high &&
         r[1].close > r[2].low &&
         r[1].close < r[3].high && r[1].close > r[3].low)
        {
         found = true;
         ext = MathMin(ext, r[1].low);
        }
     }

   // Tweezers
   if(InpUse_Tweezers)
     {
      double maxBody = MathMax(body1, body2);
      if(r[2].close < r[2].open && r[1].close > r[1].open &&
         maxBody > 0.0 &&
         MathAbs(r[1].low - r[2].low) <= 0.1 * atr &&
         MathAbs(body1 - body2) <= 0.15 * maxBody)
        {
         found = true;
         ext = MathMin(ext, MathMin(r[1].low, r[2].low));
        }
     }

   return(found);
  }

//+------------------------------------------------------------------+
bool DetectBear(const MqlRates &r[], const double atr, double &ext)
  {
   bool found = false;
   ext = 0.0;

   double range1 = r[1].high - r[1].low;
   double body1  = MathAbs(r[1].close - r[1].open);
   double body2  = MathAbs(r[2].close - r[2].open);

   // Pin Bar
   if(InpUse_PinBar && range1 > 0.0)
     {
      double upperWick = r[1].high - MathMax(r[1].open, r[1].close);
      if(upperWick >= 0.65 * range1 &&
         body1 <= 0.30 * range1 &&
         r[1].close <= r[1].low + range1 / 3.0)
        {
         found = true;
         ext = MathMax(ext, r[1].high);
        }
     }

   // Engulfing
   if(InpUse_Engulfing)
     {
      if(r[1].close < r[1].open && r[2].close > r[2].open &&
         r[1].open >= r[2].close && r[1].close < r[2].open)
        {
         found = true;
         ext = MathMax(ext, MathMax(r[1].high, r[2].high));
        }
     }

   // PPR
   if(InpUse_PPR)
     {
      if(r[2].high > r[3].high && r[1].high > r[2].high && r[1].close < r[2].low)
        {
         found = true;
         ext = MathMax(ext, r[1].high);
        }
     }

   // Fakey (false break of inside bar high)
   if(InpUse_Fakey)
     {
      bool inside = (r[2].high < r[3].high && r[2].low > r[3].low);
      if(inside &&
         r[1].high > r[2].high &&
         r[1].low >= r[2].low &&
         r[1].close < r[2].high &&
         r[1].close < r[3].high && r[1].close > r[3].low)
        {
         found = true;
         ext = MathMax(ext, r[1].high);
        }
     }

   // Tweezers
   if(InpUse_Tweezers)
     {
      double maxBody = MathMax(body1, body2);
      if(r[2].close > r[2].open && r[1].close < r[1].open &&
         maxBody > 0.0 &&
         MathAbs(r[1].high - r[2].high) <= 0.1 * atr &&
         MathAbs(body1 - body2) <= 0.15 * maxBody)
        {
         found = true;
         ext = MathMax(ext, MathMax(r[1].high, r[2].high));
        }
     }

   return(found);
  }

//+------------------------------------------------------------------+
void OpenTrade(const bool isBuy, const double ext, const bool isReversal)
  {
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0)
      return;

   double minDist = (double)SymbolInfoInteger(g_symbol, SYMBOL_TRADE_STOPS_LEVEL) * g_point;
   bool   useSmaTarget = (isReversal && InpTPMode == TP_SMA_LINE);
   string cmt = isReversal ? COMMENT_REVERSAL : COMMENT_TREND;

   double sl = 0.0, tp = 0.0, risk = 0.0, price = 0.0;

   if(isBuy)
     {
      price = NormalizeDouble(ask, g_digits);
      sl    = NormalizeDouble(ext - (double)InpSLBuffer * g_point, g_digits);
      if(sl <= 0.0 || sl >= bid - minDist)
         return;
      risk = price - sl;
      if(!useSmaTarget)
        {
         tp = NormalizeDouble(price + InpRR_Ratio * risk, g_digits);
         if(tp < bid + minDist)
            return;
        }
     }
   else
     {
      price = NormalizeDouble(bid, g_digits);
      sl    = NormalizeDouble(ext + (double)InpSLBuffer * g_point, g_digits);
      if(sl <= ask + minDist)
         return;
      risk = sl - price;
      if(!useSmaTarget)
        {
         tp = NormalizeDouble(price - InpRR_Ratio * risk, g_digits);
         if(tp <= 0.0 || tp > ask - minDist)
            return;
        }
     }

   if(risk <= 0.0)
      return;

   double lot = CalcLot(risk);
   if(lot <= 0.0)
      return;

   double margin = 0.0;
   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(ot, g_symbol, lot, price, margin))
      return;
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     {
      Print("DualRegimePA: not enough free margin");
      return;
     }

   bool ok = false;
   if(isBuy)
      ok = trade.Buy(lot, g_symbol, price, sl, tp, cmt);
   else
      ok = trade.Sell(lot, g_symbol, price, sl, tp, cmt);

   if(!ok)
      Print("DualRegimePA: order failed, retcode=", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
  }

//+------------------------------------------------------------------+
void ManagePositions()
  {
   double minDist = (double)SymbolInfoInteger(g_symbol, SYMBOL_TRADE_STOPS_LEVEL) * g_point;
   double bid = SymbolInfoDouble(g_symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(g_symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0)
      return;

   double smaNow = 0.0;
   bool   smaOk  = false;
   if(InpTPMode == TP_SMA_LINE)
     {
      double buf[];
      ArraySetAsSeries(buf, true);
      if(CopyBuffer(g_hSMA, 0, 0, 1, buf) == 1)
        {
         smaNow = buf[0];
         smaOk  = true;
        }
     }

   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != g_symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
         continue;

      long   type = PositionGetInteger(POSITION_TYPE);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      string cmt  = PositionGetString(POSITION_COMMENT);

      // Dynamic SMA target for reversal trades
      if(smaOk && cmt == COMMENT_REVERSAL)
        {
         if(type == POSITION_TYPE_BUY && bid >= smaNow)
           {
            trade.PositionClose(ticket);
            continue;
           }
         if(type == POSITION_TYPE_SELL && ask <= smaNow)
           {
            trade.PositionClose(ticket);
            continue;
           }
        }

      // Breakeven at +1R (initial risk = open - SL while SL not yet moved)
      if(InpUseBreakeven && sl > 0.0)
        {
         double newSL = NormalizeDouble(open, g_digits);
         if(type == POSITION_TYPE_BUY && sl < open - 0.5 * g_point)
           {
            double risk = open - sl;
            if(bid >= open + risk && newSL <= bid - minDist)
               trade.PositionModify(ticket, newSL, tp);
           }
         else
            if(type == POSITION_TYPE_SELL && sl > open + 0.5 * g_point)
              {
               double risk = sl - open;
               if(ask <= open - risk && newSL >= ask + minDist)
                  trade.PositionModify(ticket, newSL, tp);
              }
        }
     }
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   ManagePositions();

   datetime t0 = iTime(g_symbol, PERIOD_CURRENT, 0);
   if(t0 == 0)
      return;
   if(t0 == g_prevBarTime)
      return;
   g_prevBarTime = t0;

   if(HasPosition())
      return;

   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(g_symbol, PERIOD_CURRENT, 0, 5, r) < 5)
      return;

   double sma[];
   double atrBuf[];
   ArraySetAsSeries(sma, true);
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(g_hSMA, 0, 0, 4, sma) < 4)
      return;
   if(CopyBuffer(g_hATR, 0, 0, 4, atrBuf) < 4)
      return;

   double sma1 = sma[1];
   double atr1 = atrBuf[1];
   if(atr1 <= 0.0 || sma1 <= 0.0)
      return;

   bool slopeUp   = (sma[1] > sma[2]);
   bool slopeDown = (sma[1] < sma[2]);

   bool bullTrend = InpEnableTrendMode && slopeUp &&
                    (r[1].low > sma1 || (r[1].low <= sma1 && r[1].high >= sma1 && r[1].close >= sma1));
   bool bearTrend = InpEnableTrendMode && slopeDown &&
                    (r[1].high < sma1 || (r[1].high >= sma1 && r[1].low <= sma1 && r[1].close <= sma1));

   bool bullRev = InpEnableReversalMode && (r[1].close <= sma1 - InpExhaustionMult * atr1);
   bool bearRev = InpEnableReversalMode && (r[1].close >= sma1 + InpExhaustionMult * atr1);

   double extBull = 0.0;
   double extBear = 0.0;

   bool buySig  = false;
   bool sellSig = false;

   if(bullTrend || bullRev)
      buySig = DetectBull(r, atr1, extBull);
   if(bearTrend || bearRev)
      sellSig = DetectBear(r, atr1, extBear);

   if(buySig == sellSig)
      return;

   if(buySig)
      OpenTrade(true, extBull, bullRev);
   else
      OpenTrade(false, extBear, bearRev);
  }
//+------------------------------------------------------------------+