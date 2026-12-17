//RangeVolumeBreakout
//+------------------------------------------------------------------+
//| Copyright 2026, Grow Algo                                      |
//| Telegram: @growalgobot | growalgo_news                           |
//+------------------------------------------------------------------+
#property copyright "Grow Algo"
#property link      "https://t.me/growalgobot"
#property version   "1.00"
#property strict
#property description "Range Volume Breakout [GrowAlgo]"
#property indicator_chart_window
#property indicator_buffers 5
#property indicator_plots   1
#property indicator_label1  "RVB Signal Candles"
#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  C'255,215,0',C'168,85,247'
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

//--- Consolidation Engine
input group "Consolidation Engine"
input int                 InpConsolidationBars = 12;              // Consolidation lookback (N, min 3)
input int                 InpAtrPeriod         = 14;              // ATR period (min 1)
input double              InpAtrMultiplier     = 2.4;             // ATR multiplier for max box height
input int                 InpAdxPeriod         = 14;              // ADX period (min 1)
input double              InpAdxThreshold      = 25.0;            // ADX ceiling

//--- Volume Engine
input group "Volume Engine"
input ENUM_APPLIED_VOLUME InpVolumeType        = VOLUME_TICK;     // Volume mode
input int                 InpVolSmaPeriod      = 20;              // Volume SMA period (min 1)
input double              InpVolMultiplier     = 1.3;             // Relative volume multiplier

//--- Volume Profile (POC)
input group "Volume Profile (POC)"
input bool                InpShowProfile       = true;            // Show volume profile
input int                 InpProfileBins       = 8;               // Profile bins (4..30)
input bool                InpShowPOC           = true;            // Show POC ray & tag
input double              InpProfileMaxRatio   = 0.48;            // Max histogram width ratio (0.2..0.9)

//--- Projections Engine
input group "Projections Engine"
input bool                InpShowTargets       = true;            // Show Fibonacci targets
input double              InpFibTarget1        = 0.618;           // Target 1 ratio
input double              InpFibTarget2        = 1.618;           // Target 2 ratio

//--- Memory & Object Limits
input group "Memory & Object Limits"
input int                 InpMaxPatterns       = 4;               // Max patterns on chart (1..10)
input string              InpObjectPrefix      = "RVB_";          // Object namespace prefix

//--- Styling & Colors
input group "Styling & Colors"
input color               InpColBoxBg          = C'40,40,40';     // Box background
input color               InpColAccent         = C'0,180,216';    // Accent (borders, POC, profile)
input color               InpColBreakout       = C'255,215,0';    // True breakout candle
input color               InpColFakeout        = C'168,85,247';   // Fakeout candle / sweep label
input color               InpColTargets        = C'236,72,153';   // Targets & labels

//--- HUD / Dashboard
input group "HUD / Dashboard"
input bool                InpShowHUD           = true;            // Show HUD
input ENUM_BASE_CORNER    InpHudCorner         = CORNER_RIGHT_UPPER; // HUD corner

//--- Alerts Configuration
input group "Alerts Configuration"
input bool                InpAlertPopup        = true;            // Popup alerts
input bool                InpAlertPush         = false;           // Push notifications
input bool                InpAlertSound        = true;            // Sound alerts
input bool                InpAlertEmail        = false;           // Email alerts

//+------------------------------------------------------------------+
//| Pattern structure                                                |
//+------------------------------------------------------------------+
struct SPatternInstance
  {
   int               id;
   datetime          leftTime;
   datetime          rightTime;
   double            boxHigh;
   double            boxLow;
   bool              isCompleted;
   string            boxName;
   string            borderName;
   string            pocLineName;
   string            pocLabelName;
   string            profileObjNames;
   string            targetLineNames;
   string            sweepLabelNames;
  };

//--- buffers
double BufO[];
double BufH[];
double BufL[];
double BufC[];
double BufClr[];

//--- handles & data
int    g_hATR = INVALID_HANDLE;
int    g_hADX = INVALID_HANDLE;
double g_atr[];
double g_adx[];

//--- effective parameters
int    g_N        = 12;
int    g_atrP     = 14;
int    g_adxP     = 14;
int    g_volP     = 20;
int    g_bins     = 8;
int    g_maxPat   = 4;
double g_ratio    = 0.48;
int    g_minBars  = 50;

//--- state
SPatternInstance g_patterns[];
bool     g_hasActive        = false;
int      g_idCounter        = 0;
int      g_fakeCounter      = 0;
datetime g_lastProcessed    = 0;
datetime g_lastBarTime      = 0;
string   g_status           = "SCANNING";
color    g_statusColor      = clrSilver;
double   g_lastVolRatio     = 0.0;
double   g_lastClose        = 0.0;

//+------------------------------------------------------------------+
int IMax(const int a,const int b) { return (a>b ? a : b); }
int IMin(const int a,const int b) { return (a<b ? a : b); }

//+------------------------------------------------------------------+
color Blend(const color a,const color b,const double t)
  {
   int ia=(int)a;
   int ib=(int)b;
   int ra=ia&0xFF, ga=(ia>>8)&0xFF, ba=(ia>>16)&0xFF;
   int rb=ib&0xFF, gb=(ib>>8)&0xFF, bb=(ib>>16)&0xFF;
   int rr=(int)MathRound(ra*t+rb*(1.0-t));
   int gg=(int)MathRound(ga*t+gb*(1.0-t));
   int bl=(int)MathRound(ba*t+bb*(1.0-t));
   return (color)((bl<<16)|(gg<<8)|rr);
  }

//+------------------------------------------------------------------+
string TfString()
  {
   return StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period),7);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0,BufO,INDICATOR_DATA);
   SetIndexBuffer(1,BufH,INDICATOR_DATA);
   SetIndexBuffer(2,BufL,INDICATOR_DATA);
   SetIndexBuffer(3,BufC,INDICATOR_DATA);
   SetIndexBuffer(4,BufClr,INDICATOR_COLOR_INDEX);
   ArraySetAsSeries(BufO,true);
   ArraySetAsSeries(BufH,true);
   ArraySetAsSeries(BufL,true);
   ArraySetAsSeries(BufC,true);
   ArraySetAsSeries(BufClr,true);

   PlotIndexSetInteger(0,PLOT_COLOR_INDEXES,2);
   PlotIndexSetInteger(0,PLOT_LINE_COLOR,0,InpColBreakout);
   PlotIndexSetInteger(0,PLOT_LINE_COLOR,1,InpColFakeout);
   PlotIndexSetDouble(0,PLOT_EMPTY_VALUE,EMPTY_VALUE);

   g_N      = IMax(3,InpConsolidationBars);
   g_atrP   = IMax(1,InpAtrPeriod);
   g_adxP   = IMax(1,InpAdxPeriod);
   g_volP   = IMax(1,InpVolSmaPeriod);
   g_bins   = IMin(30,IMax(4,InpProfileBins));
   g_maxPat = IMin(10,IMax(1,InpMaxPatterns));
   g_ratio  = MathMin(0.9,MathMax(0.2,InpProfileMaxRatio));
   g_minBars= IMax(g_N,IMax(g_volP,IMax(g_atrP+1,2*g_adxP+2)))+1;

   ArraySetAsSeries(g_atr,true);
   ArraySetAsSeries(g_adx,true);

   g_hATR=iATR(_Symbol,_Period,g_atrP);
   g_hADX=iADX(_Symbol,_Period,g_adxP);
   if(g_hATR==INVALID_HANDLE || g_hADX==INVALID_HANDLE)
     {
      Print("RVB: failed to create indicator handles");
      return(INIT_FAILED);
     }

   IndicatorSetString(INDICATOR_SHORTNAME,"Range Volume Breakout [GrowAlgo]");
   IndicatorSetInteger(INDICATOR_DIGITS,_Digits);
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0,InpObjectPrefix);
   if(g_hATR!=INVALID_HANDLE) IndicatorRelease(g_hATR);
   if(g_hADX!=INVALID_HANDLE) IndicatorRelease(g_hADX);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Object helpers                                                   |
//+------------------------------------------------------------------+
bool MakeRect(const string name,const datetime t1,const double p1,const datetime t2,const double p2,
              const color clr,const bool fill,const bool back,const int width)
  {
   bool created=false;
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_RECTANGLE,0,t1,p1,t2,p2)) return false;
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      created=true;
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,t1);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,NormalizeDouble(p1,_Digits));
   ObjectSetInteger(0,name,OBJPROP_TIME,1,t2);
   ObjectSetDouble(0,name,OBJPROP_PRICE,1,NormalizeDouble(p2,_Digits));
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_FILL,fill);
   ObjectSetInteger(0,name,OBJPROP_BACK,back);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,width);
   ObjectSetInteger(0,name,OBJPROP_STYLE,STYLE_SOLID);
   return created;
  }

//+------------------------------------------------------------------+
bool MakeTrend(const string name,const datetime t1,const double p1,const datetime t2,const double p2,
               const color clr,const ENUM_LINE_STYLE style,const int width)
  {
   bool created=false;
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_TREND,0,t1,p1,t2,p2)) return false;
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      created=true;
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,t1);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,NormalizeDouble(p1,_Digits));
   ObjectSetInteger(0,name,OBJPROP_TIME,1,t2);
   ObjectSetDouble(0,name,OBJPROP_PRICE,1,NormalizeDouble(p2,_Digits));
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_STYLE,style);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,width);
   ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   return created;
  }

//+------------------------------------------------------------------+
bool MakeText(const string name,const datetime t,const double p,const string txt,
              const color clr,const ENUM_ANCHOR_POINT anchor)
  {
   bool created=false;
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_TEXT,0,t,p)) return false;
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      created=true;
     }
   ObjectSetInteger(0,name,OBJPROP_TIME,0,t);
   ObjectSetDouble(0,name,OBJPROP_PRICE,0,NormalizeDouble(p,_Digits));
   ObjectSetString(0,name,OBJPROP_TEXT,txt);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial Bold");
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,anchor);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   return created;
  }

//+------------------------------------------------------------------+
void DeleteNameList(const string list)
  {
   if(StringLen(list)==0) return;
   string parts[];
   int n=StringSplit(list,(ushort)';',parts);
   for(int i=0;i<n;i++)
      if(StringLen(parts[i])>0)
         ObjectDelete(0,parts[i]);
  }

//+------------------------------------------------------------------+
void DeletePatternObjects(const int idx)
  {
   if(idx<0 || idx>=ArraySize(g_patterns)) return;
   ObjectDelete(0,g_patterns[idx].boxName);
   ObjectDelete(0,g_patterns[idx].borderName);
   ObjectDelete(0,g_patterns[idx].pocLineName);
   ObjectDelete(0,g_patterns[idx].pocLabelName);
   DeleteNameList(g_patterns[idx].profileObjNames);
   DeleteNameList(g_patterns[idx].targetLineNames);
   DeleteNameList(g_patterns[idx].sweepLabelNames);
   ObjectsDeleteAll(0,InpObjectPrefix+"P"+IntegerToString(g_patterns[idx].id)+"_");
  }

//+------------------------------------------------------------------+
void ClearAllTargets()
  {
   int n=ArraySize(g_patterns);
   for(int i=0;i<n;i++)
     {
      DeleteNameList(g_patterns[i].targetLineNames);
      g_patterns[i].targetLineNames="";
     }
  }

//+------------------------------------------------------------------+
void ResetAll()
  {
   ObjectsDeleteAll(0,InpObjectPrefix);
   ArrayResize(g_patterns,0);
   g_hasActive=false;
   g_idCounter=0;
   g_fakeCounter=0;
   g_lastProcessed=0;
   g_status="SCANNING";
   g_statusColor=clrSilver;
   g_lastVolRatio=0.0;
   g_lastClose=0.0;
  }

//+------------------------------------------------------------------+
//| FIFO pattern add                                                 |
//+------------------------------------------------------------------+
int AddPattern(const datetime lt,const datetime rt,const double bh,const double bl)
  {
   int n=ArraySize(g_patterns);
   ArrayResize(g_patterns,n+1);
   g_idCounter++;
   string base=InpObjectPrefix+"P"+IntegerToString(g_idCounter)+"_";
   g_patterns[n].id=g_idCounter;
   g_patterns[n].leftTime=lt;
   g_patterns[n].rightTime=rt;
   g_patterns[n].boxHigh=bh;
   g_patterns[n].boxLow=bl;
   g_patterns[n].isCompleted=false;
   g_patterns[n].boxName=base+"BOX";
   g_patterns[n].borderName=base+"BRD";
   g_patterns[n].pocLineName=base+"POC";
   g_patterns[n].pocLabelName=base+"POCL";
   g_patterns[n].profileObjNames="";
   g_patterns[n].targetLineNames="";
   g_patterns[n].sweepLabelNames="";

   while(ArraySize(g_patterns)>g_maxPat)
     {
      DeletePatternObjects(0);
      int sz=ArraySize(g_patterns);
      for(int i=1;i<sz;i++)
         g_patterns[i-1]=g_patterns[i];
      ArrayResize(g_patterns,sz-1);
     }
   return ArraySize(g_patterns)-1;
  }

//+------------------------------------------------------------------+
double GetVol(const int s,const long &tv[],const long &rv[])
  {
   if(InpVolumeType==VOLUME_REAL) return (double)rv[s];
   return (double)tv[s];
  }

//+------------------------------------------------------------------+
void SetCandle(const int s,const double &open[],const double &high[],const double &low[],
               const double &close[],const double clrIdx)
  {
   BufO[s]=open[s];
   BufH[s]=high[s];
   BufL[s]=low[s];
   BufC[s]=close[s];
   BufClr[s]=clrIdx;
  }

//+------------------------------------------------------------------+
void Notify(const string msg)
  {
   if(InpAlertPopup) Alert(msg);
   if(InpAlertPush)
     {
      if(!SendNotification(msg)) Print("RVB: push failed, error ",GetLastError());
     }
   if(InpAlertSound)
     {
      if(!PlaySound("alert.wav")) Print("RVB: sound failed");
     }
   if(InpAlertEmail)
     {
      if(!SendMail("RVB Signal "+_Symbol,msg)) Print("RVB: email failed, error ",GetLastError());
     }
  }

//+------------------------------------------------------------------+
//| Draw pattern box, profile, POC                                   |
//+------------------------------------------------------------------+
void DrawPattern(const int idx,const int rates_total,const double &high[],const double &low[],
                 const double &close[],const long &tv[],const long &rv[])
  {
   if(idx<0 || idx>=ArraySize(g_patterns)) return;
   datetime lt=g_patterns[idx].leftTime;
   datetime rt=g_patterns[idx].rightTime;
   double bh=g_patterns[idx].boxHigh;
   double bl=g_patterns[idx].boxLow;

   MakeRect(g_patterns[idx].boxName,lt,bh,rt,bl,InpColBoxBg,true,true,1);
   MakeRect(g_patterns[idx].borderName,lt,bh,rt,bl,InpColAccent,false,true,1);

   double bs=(bh-bl)/g_bins;
   if(bs<=0.0) return;

   int ls=iBarShift(_Symbol,_Period,lt,false);
   int rs=iBarShift(_Symbol,_Period,rt,false);
   if(ls<0 || rs<0) return;

   double bv[];
   ArrayResize(bv,g_bins);
   ArrayInitialize(bv,0.0);
   for(int sh=ls;sh>=rs;sh--)
     {
      if(sh<0 || sh>=rates_total) continue;
      double tp=(high[sh]+low[sh]+close[sh])/3.0;
      int k=(int)MathFloor((tp-bl)/bs);
      if(k<0) k=0;
      if(k>=g_bins) k=g_bins-1;
      bv[k]+=GetVol(sh,tv,rv);
     }

   int maxK=0;
   double maxV=0.0;
   for(int k=0;k<g_bins;k++)
      if(bv[k]>maxV) { maxV=bv[k]; maxK=k; }

   double pocPrice=bl+maxK*bs+bs/2.0;
   long span=(long)rt-(long)lt;
   if(span<=0) span=(long)PeriodSeconds();
   color normalClr=Blend(InpColAccent,InpColBoxBg,0.5);
   double inset=bs*0.08;

   if(InpShowProfile && maxV>0.0)
     {
      string base=InpObjectPrefix+"P"+IntegerToString(g_patterns[idx].id)+"_BIN";
      for(int k=0;k<g_bins;k++)
        {
         long w=(long)(span*g_ratio*bv[k]/maxV);
         datetime t2=(datetime)((long)lt+w);
         string nm=base+IntegerToString(k);
         color c=(k==maxK ? InpColAccent : normalClr);
         if(MakeRect(nm,lt,bl+k*bs+inset,t2,bl+(k+1)*bs-inset,c,true,true,1))
            g_patterns[idx].profileObjNames+=nm+";";
        }
     }

   if(InpShowPOC && maxV>0.0)
     {
      MakeTrend(g_patterns[idx].pocLineName,lt,pocPrice,rt,pocPrice,InpColAccent,STYLE_SOLID,2);
      MakeText(g_patterns[idx].pocLabelName,rt,pocPrice,"POC",InpColAccent,ANCHOR_LEFT_LOWER);
     }
  }

//+------------------------------------------------------------------+
void DrawTargets(const int idx,const bool bull,const datetime t0)
  {
   ClearAllTargets();
   double bh=g_patterns[idx].boxHigh;
   double bl=g_patterns[idx].boxLow;
   double hgt=bh-bl;
   double t1=bull ? bh+hgt*InpFibTarget1 : bl-hgt*InpFibTarget1;
   double t2=bull ? bh+hgt*InpFibTarget2 : bl-hgt*InpFibTarget2;
   datetime te=(datetime)((long)t0+15*(long)PeriodSeconds());
   string base=InpObjectPrefix+"P"+IntegerToString(g_patterns[idx].id)+"_";
   string n1=base+"T1", n1l=base+"T1L", n2=base+"T2", n2l=base+"T2L";
   MakeTrend(n1,t0,t1,te,t1,InpColTargets,STYLE_DASH,1);
   MakeTrend(n2,t0,t2,te,t2,InpColTargets,STYLE_DASH,1);
   MakeText(n1l,te,t1,"T1 "+DoubleToString(InpFibTarget1*100.0,1)+"%",InpColTargets,ANCHOR_RIGHT_LOWER);
   MakeText(n2l,te,t2,"T2 "+DoubleToString(InpFibTarget2*100.0,1)+"%",InpColTargets,ANCHOR_RIGHT_LOWER);
   g_patterns[idx].targetLineNames=n1+";"+n1l+";"+n2+";"+n2l+";";
  }

//+------------------------------------------------------------------+
//| Process one closed bar                                           |
//+------------------------------------------------------------------+
void ProcessBar(const int s,const int rates_total,const bool live,const datetime &time[],
                const double &open[],const double &high[],const double &low[],const double &close[],
                const long &tv[],const long &rv[])
  {
   if(s+g_volP>rates_total) return;
   double vol=GetVol(s,tv,rv);
   double sma=0.0;
   for(int k=0;k<g_volP;k++) sma+=GetVol(s+k,tv,rv);
   sma/=g_volP;
   bool spike=(sma>0.0 && vol>sma*InpVolMultiplier);
   g_lastVolRatio=(sma>0.0 ? vol/sma : 0.0);
   g_lastClose=close[s];

   string tag="RVB ["+_Symbol+", "+TfString()+"]: ";

   if(g_hasActive)
     {
      int idx=ArraySize(g_patterns)-1;
      double bh=g_patterns[idx].boxHigh;
      double bl=g_patterns[idx].boxLow;

      if(close[s]>bh && spike)
        {
         g_patterns[idx].isCompleted=true;
         g_patterns[idx].rightTime=time[s];
         g_hasActive=false;
         SetCandle(s,open,high,low,close,0.0);
         if(InpShowTargets) DrawTargets(idx,true,time[s]);
         g_status="BULL BREAKOUT";
         g_statusColor=C'34,197,94';
         if(live) Notify(tag+"Bullish Breakout Confirmed with High Volume!");
        }
      else if(close[s]<bl && spike)
        {
         g_patterns[idx].isCompleted=true;
         g_patterns[idx].rightTime=time[s];
         g_hasActive=false;
         SetCandle(s,open,high,low,close,0.0);
         if(InpShowTargets) DrawTargets(idx,false,time[s]);
         g_status="BEAR BREAKOUT";
         g_statusColor=C'239,68,68';
         if(live) Notify(tag+"Bearish Breakout Confirmed with High Volume!");
        }
      else if(close[s]>bh || close[s]<bl)
        {
         g_patterns[idx].isCompleted=true;
         g_patterns[idx].rightTime=time[s];
         g_hasActive=false;
        }
      else
        {
         g_patterns[idx].rightTime=time[s];
         bool fake=false;
         if(high[s]>bh && close[s]<=bh && spike)
           {
            fake=true;
            SetCandle(s,open,high,low,close,1.0);
            g_fakeCounter++;
            string nm=InpObjectPrefix+"P"+IntegerToString(g_patterns[idx].id)+"_FK"+IntegerToString(g_fakeCounter);
            if(MakeText(nm,time[s],high[s],"FAKE HIGH",InpColFakeout,ANCHOR_LOWER))
               g_patterns[idx].sweepLabelNames+=nm+";";
            g_status="FAKE HIGH";
            g_statusColor=InpColFakeout;
            if(live) Notify(tag+"Liquidity Sweep Above Range - Price Closed Inside!");
           }
         if(low[s]<bl && close[s]>=bl && spike)
           {
            fake=true;
            SetCandle(s,open,high,low,close,1.0);
            g_fakeCounter++;
            string nm=InpObjectPrefix+"P"+IntegerToString(g_patterns[idx].id)+"_FK"+IntegerToString(g_fakeCounter);
            if(MakeText(nm,time[s],low[s],"FAKE LOW",InpColFakeout,ANCHOR_UPPER))
               g_patterns[idx].sweepLabelNames+=nm+";";
            g_status="FAKE LOW";
            g_statusColor=InpColFakeout;
            if(live) Notify(tag+"Liquidity Sweep Below Range - Price Closed Inside!");
           }
         if(!fake)
           {
            g_status="CONSOLIDATION";
            g_statusColor=InpColAccent;
           }
        }
      if(live) DrawPattern(idx,rates_total,high,low,close,tv,rv);
      return;
     }

   if(s+g_minBars>=rates_total) return;
   if(s>=ArraySize(g_atr) || s>=ArraySize(g_adx)) return;
   double atr=g_atr[s];
   double adx=g_adx[s];
   if(atr==EMPTY_VALUE || adx==EMPTY_VALUE || atr<=0.0) return;

   double hh=high[s];
   double ll=low[s];
   for(int k=1;k<g_N;k++)
     {
      if(high[s+k]>hh) hh=high[s+k];
      if(low[s+k]<ll) ll=low[s+k];
     }
   double rangeH=hh-ll;
   if(rangeH>0.0 && rangeH<=atr*InpAtrMultiplier && adx<InpAdxThreshold)
     {
      int idx=AddPattern(time[s+g_N-1],time[s],hh,ll);
      g_hasActive=true;
      g_status="CONSOLIDATION";
      g_statusColor=InpColAccent;
      if(live) DrawPattern(idx,rates_total,high,low,close,tv,rv);
     }
  }

//+------------------------------------------------------------------+
//| HUD                                                              |
//+------------------------------------------------------------------+
void HudLabel(const string name,const int x,const int y,const string txt,const color clr,
              const int size,const string font)
  {
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_LABEL,0,0,0)) return;
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,name,OBJPROP_CORNER,InpHudCorner);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetString(0,name,OBJPROP_TEXT,txt);
   ObjectSetString(0,name,OBJPROP_FONT,font);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
  }

//+------------------------------------------------------------------+
void UpdateHUD()
  {
   if(!InpShowHUD) return;
   const int M=10, W=260, PAD=10, LH=18, HDR=24;
   const int H=HDR+4*LH+PAD*2;
   bool right=(InpHudCorner==CORNER_RIGHT_UPPER || InpHudCorner==CORNER_RIGHT_LOWER);
   bool lower=(InpHudCorner==CORNER_LEFT_LOWER || InpHudCorner==CORNER_RIGHT_LOWER);

   string bg=InpObjectPrefix+"HUD_BG";
   if(ObjectFind(0,bg)<0)
     {
      if(ObjectCreate(0,bg,OBJ_RECTANGLE_LABEL,0,0,0))
        {
         ObjectSetInteger(0,bg,OBJPROP_SELECTABLE,false);
         ObjectSetInteger(0,bg,OBJPROP_HIDDEN,true);
        }
     }
   ObjectSetInteger(0,bg,OBJPROP_CORNER,InpHudCorner);
   ObjectSetInteger(0,bg,OBJPROP_XDISTANCE,right ? M+W : M);
   ObjectSetInteger(0,bg,OBJPROP_YDISTANCE,lower ? M+H : M);
   ObjectSetInteger(0,bg,OBJPROP_XSIZE,W);
   ObjectSetInteger(0,bg,OBJPROP_YSIZE,H);
   ObjectSetInteger(0,bg,OBJPROP_BGCOLOR,C'20,20,24');
   ObjectSetInteger(0,bg,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,bg,OBJPROP_COLOR,InpColAccent);
   ObjectSetInteger(0,bg,OBJPROP_BACK,false);

   int xKey=right ? M+W-PAD : M+PAD;
   int xVal=right ? M+W-PAD-110 : M+PAD+110;

   int y0=lower ? M+H-PAD : M+PAD;
   HudLabel(InpObjectPrefix+"HUD_T",xKey,y0,"RANGE VOL BREAKOUT [GrowAlgo]",InpColAccent,9,"Arial Bold");

   string keys[4]={"Status","Flat Length","Range Height","Vol Ratio"};
   string vals[4];
   color  cols[4];

   int len=0;
   double hgt=0.0;
   int n=ArraySize(g_patterns);
   if(n>0)
     {
      int ls=iBarShift(_Symbol,_Period,g_patterns[n-1].leftTime,false);
      int rs=iBarShift(_Symbol,_Period,g_patterns[n-1].rightTime,false);
      if(ls>=0 && rs>=0) len=ls-rs+1;
      hgt=g_patterns[n-1].boxHigh-g_patterns[n-1].boxLow;
     }
   double pts=(_Point>0.0 ? hgt/_Point : 0.0);
   double pct=(g_lastClose>0.0 ? hgt/g_lastClose*100.0 : 0.0);

   vals[0]=g_status;
   cols[0]=g_statusColor;
   vals[1]=IntegerToString(len)+" bars"+(g_hasActive ? " (active)" : "");
   cols[1]=clrWhite;
   vals[2]=StringFormat("%.0f pts | %.2f%%",pts,pct);
   cols[2]=clrWhite;
   vals[3]=StringFormat("%.2fx",g_lastVolRatio);
   cols[3]=(g_lastVolRatio>InpVolMultiplier ? InpColBreakout : clrSilver);

   for(int i=0;i<4;i++)
     {
      int off=HDR+i*LH;
      int y=lower ? M+H-PAD-off : M+PAD+off;
      HudLabel(InpObjectPrefix+"HUD_K"+IntegerToString(i),xKey,y,keys[i]+":",clrSilver,8,"Arial");
      HudLabel(InpObjectPrefix+"HUD_V"+IntegerToString(i),xVal,y,vals[i],cols[i],8,"Arial Bold");
     }
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   if(rates_total<g_minBars+3) return(0);

   ArraySetAsSeries(time,true);
   ArraySetAsSeries(open,true);
   ArraySetAsSeries(high,true);
   ArraySetAsSeries(low,true);
   ArraySetAsSeries(close,true);
   ArraySetAsSeries(tick_volume,true);
   ArraySetAsSeries(volume,true);

   if(BarsCalculated(g_hATR)<rates_total || BarsCalculated(g_hADX)<rates_total) return(0);

   bool fullRebuild=(prev_calculated==0 || g_lastProcessed==0);
   if(fullRebuild)
     {
      ResetAll();
      ArrayInitialize(BufO,EMPTY_VALUE);
      ArrayInitialize(BufH,EMPTY_VALUE);
      ArrayInitialize(BufL,EMPTY_VALUE);
      ArrayInitialize(BufC,EMPTY_VALUE);
      ArrayInitialize(BufClr,0.0);
     }
   else
     {
      int newBars=rates_total-prev_calculated;
      for(int i=0;i<=newBars && i<rates_total;i++)
        {
         BufO[i]=EMPTY_VALUE;
         BufH[i]=EMPTY_VALUE;
         BufL[i]=EMPTY_VALUE;
         BufC[i]=EMPTY_VALUE;
         BufClr[i]=0.0;
        }
     }

   if(fullRebuild || time[0]!=g_lastBarTime)
     {
      int maxShift=0;
      if(fullRebuild)
         maxShift=rates_total-g_minBars-2;
      else
        {
         int s=1;
         while(s<rates_total-1 && time[s]>g_lastProcessed) s++;
         maxShift=s-1;
        }

      if(maxShift>=1)
        {
         int need=IMin(rates_total,maxShift+g_N+2);
         if(CopyBuffer(g_hATR,0,0,need,g_atr)<need || CopyBuffer(g_hADX,0,0,need,g_adx)<need)
            return(fullRebuild ? 0 : prev_calculated);

         bool live=!fullRebuild;
         for(int s=maxShift;s>=1;s--)
            ProcessBar(s,rates_total,live,time,open,high,low,close,tick_volume,volume);
        }

      g_lastProcessed=time[1];
      g_lastBarTime=time[0];

      if(fullRebuild)
        {
         int n=ArraySize(g_patterns);
         for(int i=0;i<n;i++)
            DrawPattern(i,rates_total,high,low,close,tick_volume,volume);
        }
     }

   UpdateHUD();
   ChartRedraw(0);
   return(rates_total);
  }
//+------------------------------------------------------------------+