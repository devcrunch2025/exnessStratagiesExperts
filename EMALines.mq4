
//+------------------------------------------------------------------+
//| BVM BTC Dynamic Price Range EA V3.0                              |
//| Platform : MetaTrader 4                                          |
//| Language : MQL4                                                  |
//| Analysis : M1 Historical Swing + EMA Angle Filter                |
//| Trading  : NO AUTOMATIC ORDERS                                    |
//+------------------------------------------------------------------+
#property strict
#property version "3.00"
#property description "BVM BTC Dynamic Range Curves with EMA30 Angle Filter"

//====================================================================
// INPUT SETTINGS
//====================================================================

input ENUM_TIMEFRAMES TimeFrame = PERIOD_M1;

input int HistoryBars = 5000;
input int DisplayBars = 400;

input double Gap500  = 500.0;
input double Gap1000 = 1000.0;
input double Gap2000 = 2000.0;

input int EMA200Period = 200;
input int EMA30Period  = 30;

input int AngleLookback = 5;
input int ATRPeriod = 14;
input double MaxEMAAngle = 3.0;

input bool Show500  = true;
input bool Show1000 = true;
input bool Show2000 = true;

input bool ShowEMA200 = true;
input bool ShowEMA30 = true;

input bool EnableAlerts = true;

//====================================================================
// COLORS
//====================================================================

input color High500Color = clrLime;
input color Low500Color  = clrRed;
input color Mid500Color  = clrYellow;

input color High1000Color = clrAqua;
input color Low1000Color  = clrMagenta;
input color Mid1000Color  = clrOrange;

input color High2000Color = clrBlue;
input color Low2000Color  = clrPurple;
input color Mid2000Color  = clrWhite;

input color EMA200Color = clrOrange;
input color EMA30Color  = clrDodgerBlue;

//====================================================================
// RANGE STRUCTURE
//====================================================================

struct RangeData
{
   int direction;

   double pivot;
   double extreme;

   double highest;
   double lowest;
   double midpoint;

   bool reversal;
};

RangeData R500;
RangeData R1000;
RangeData R2000;

datetime LastClosedBar = 0;

//====================================================================
// INITIALIZE RANGE
//====================================================================

void InitRange(RangeData &r)
{
   r.direction = 0;

   r.pivot = 0;
   r.extreme = 0;

   r.highest = 0;
   r.lowest = 0;
   r.midpoint = 0;

   r.reversal = false;
}

//====================================================================
// UPDATE PRICE RANGE
//====================================================================

void UpdateRange(
   RangeData &r,
   double high,
   double low,
   double close,
   double gap
)
{
   r.reversal = false;

   if(r.pivot == 0)
   {
      r.pivot = close;
      r.extreme = close;
   }

   // INITIAL MOVEMENT
   if(r.direction == 0)
   {
      if(high - r.pivot >= gap)
      {
         r.direction = 1;
         r.extreme = high;
      }
      else if(r.pivot - low >= gap)
      {
         r.direction = -1;
         r.extreme = low;
      }
   }

   // UPWARD SWING
   else if(r.direction == 1)
   {
      r.extreme = MathMax(r.extreme,high);

      if(close <= r.extreme - gap)
      {
         r.pivot = r.extreme;

         r.direction = -1;
         r.extreme = low;

         r.reversal = true;
      }
   }

   // DOWNWARD SWING
   else if(r.direction == -1)
   {
      r.extreme = MathMin(r.extreme,low);

      if(close >= r.extreme + gap)
      {
         r.pivot = r.extreme;

         r.direction = 1;
         r.extreme = high;

         r.reversal = true;
      }
   }

   r.highest = MathMax(r.pivot,r.extreme);
   r.lowest = MathMin(r.pivot,r.extreme);

   r.midpoint = (r.highest + r.lowest) / 2.0;
}

//====================================================================
// EMA ANGLE CALCULATION
// ATR NORMALIZED ANGLE
//====================================================================

double GetEMA30Angle(int shift)
{
   double emaNow = iMA(
      Symbol(),
      TimeFrame,
      EMA30Period,
      0,
      MODE_EMA,
      PRICE_CLOSE,
      shift
   );

   double emaPast = iMA(
      Symbol(),
      TimeFrame,
      EMA30Period,
      0,
      MODE_EMA,
      PRICE_CLOSE,
      shift + AngleLookback
   );

   double atr = iATR(
      Symbol(),
      TimeFrame,
      ATRPeriod,
      shift
   );

   if(atr <= 0 || emaNow <= 0 || emaPast <= 0)
      return 999.0;

   double slope =
      (emaNow - emaPast) /
      (atr * AngleLookback);

   double angle =
      MathArctan(slope) *
      180.0 / 3.141592653589793;

   return angle;
}

//====================================================================
// FILTER CONDITION
//====================================================================

bool IsRangeAllowed(int shift)
{
   double angle = GetEMA30Angle(shift);

   return (MathAbs(angle) < MaxEMAAngle);
}

//====================================================================
// DRAW CURVE SEGMENT
//====================================================================

void DrawCurveSegment(
   string name,
   datetime t1,
   double p1,
   datetime t2,
   double p2,
   color clr,
   int width,
   ENUM_LINE_STYLE style
)
{
   if(p1 <= 0 || p2 <= 0)
      return;

   if(t1 <= 0 || t2 <= 0)
      return;

   if(!ObjectCreate(
      0,
      name,
      OBJ_TREND,
      0,
      t1,
      p1,
      t2,
      p2
   ))
      return;

   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,width);
   ObjectSetInteger(0,name,OBJPROP_STYLE,style);

   ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);

   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
}

//====================================================================
// DRAW RANGE CURVES
//====================================================================

void DrawRangeCurves(
   string prefix,
   double &high[],
   double &low[],
   double &mid[],
   bool &allowed[],
   color highColor,
   color lowColor,
   color midColor,
   int count
)
{
   for(int s=count-1; s>=2; s--)
   {
      if(s > DisplayBars)
         continue;

      // Both candles must pass EMA angle filter
      if(!allowed[s] || !allowed[s-1])
         continue;

      datetime t1 = iTime(Symbol(),TimeFrame,s);
      datetime t2 = iTime(Symbol(),TimeFrame,s-1);

      DrawCurveSegment(
         prefix+"_HIGH_"+IntegerToString(s),
         t1,high[s],
         t2,high[s-1],
         highColor,2,STYLE_SOLID
      );

      DrawCurveSegment(
         prefix+"_LOW_"+IntegerToString(s),
         t1,low[s],
         t2,low[s-1],
         lowColor,2,STYLE_SOLID
      );

      DrawCurveSegment(
         prefix+"_MID_"+IntegerToString(s),
         t1,mid[s],
         t2,mid[s-1],
         midColor,1,STYLE_DOT
      );
   }
}

//====================================================================
// DRAW EMA CURVE
//====================================================================

void DrawEMACurve(
   string prefix,
   int period,
   color clr,
   int width,
   int count
)
{
   for(int s=count-1; s>=2; s--)
   {
      if(s > DisplayBars)
         continue;

      double ema1 = iMA(
         Symbol(),TimeFrame,period,
         0,MODE_EMA,PRICE_CLOSE,s
      );

      double ema2 = iMA(
         Symbol(),TimeFrame,period,
         0,MODE_EMA,PRICE_CLOSE,s-1
      );

      datetime t1 = iTime(Symbol(),TimeFrame,s);
      datetime t2 = iTime(Symbol(),TimeFrame,s-1);

      DrawCurveSegment(
         prefix+"_"+IntegerToString(s),
         t1,ema1,
         t2,ema2,
         clr,width,STYLE_SOLID
      );
   }
}

//====================================================================
// DIRECTION TEXT
//====================================================================

string DirectionText(int direction)
{
   if(direction == 1)
      return "UP";

   if(direction == -1)
      return "DOWN";

   return "INITIAL";
}

//====================================================================
// HISTORICAL RECONSTRUCTION AND DRAWING
//====================================================================

void RebuildHistory(bool sendAlerts)
{
   ObjectsDeleteAll(0,"BVM_");

   InitRange(R500);
   InitRange(R1000);
   InitRange(R2000);

   int bars = iBars(Symbol(),TimeFrame);

   int count = MathMin(
      bars - 1,
      HistoryBars
   );

   if(count < AngleLookback + ATRPeriod + 5)
   {
      Comment("BVM: Waiting for sufficient historical candles.");
      return;
   }

   // Historical storage
   double h500[], l500[], m500[];
   double h1000[], l1000[], m1000[];
   double h2000[], l2000[], m2000[];

   bool allowed[];

   ArrayResize(h500,count+1);
   ArrayResize(l500,count+1);
   ArrayResize(m500,count+1);

   ArrayResize(h1000,count+1);
   ArrayResize(l1000,count+1);
   ArrayResize(m1000,count+1);

   ArrayResize(h2000,count+1);
   ArrayResize(l2000,count+1);
   ArrayResize(m2000,count+1);

   ArrayResize(allowed,count+1);

   // Reconstruct candles from oldest to newest
   for(int i=count; i>=1; i--)
   {
      double high = iHigh(Symbol(),TimeFrame,i);
      double low = iLow(Symbol(),TimeFrame,i);
      double close = iClose(Symbol(),TimeFrame,i);

      if(high <= 0 || low <= 0 || close <= 0)
         continue;

      UpdateRange(R500,high,low,close,Gap500);
      UpdateRange(R1000,high,low,close,Gap1000);
      UpdateRange(R2000,high,low,close,Gap2000);

      // Save historical values
      h500[i] = R500.highest;
      l500[i] = R500.lowest;
      m500[i] = R500.midpoint;

      h1000[i] = R1000.highest;
      l1000[i] = R1000.lowest;
      m1000[i] = R1000.midpoint;

      h2000[i] = R2000.highest;
      l2000[i] = R2000.lowest;
      m2000[i] = R2000.midpoint;

      allowed[i] = IsRangeAllowed(i);
   }

   // Save latest closed candle filter
   double currentAngle = GetEMA30Angle(1);

   bool filterActive =
      MathAbs(currentAngle) < MaxEMAAngle;

   // Draw $500 curves
   if(Show500)
   {
      DrawRangeCurves(
         "BVM_500",
         h500,l500,m500,allowed,
         High500Color,Low500Color,Mid500Color,
         count
      );
   }

   // Draw $1000 curves
   if(Show1000)
   {
      DrawRangeCurves(
         "BVM_1000",
         h1000,l1000,m1000,allowed,
         High1000Color,Low1000Color,Mid1000Color,
         count
      );
   }

   // Draw $2000 curves
   if(Show2000)
   {
      DrawRangeCurves(
         "BVM_2000",
         h2000,l2000,m2000,allowed,
         High2000Color,Low2000Color,Mid2000Color,
         count
      );
   }

   // EMA 200 always visible
   if(ShowEMA200)
   {
      DrawEMACurve(
         "BVM_EMA200",
         EMA200Period,
         EMA200Color,
         2,
         count
      );
   }

   // EMA 30 filter curve always visible
   if(ShowEMA30)
   {
      DrawEMACurve(
         "BVM_EMA30",
         EMA30Period,
         EMA30Color,
         1,
         count
      );
   }

   // Dashboard
   double price = iClose(Symbol(),TimeFrame,1);

   string filterStatus =
      filterActive ? "ACTIVE - CURVES VISIBLE"
                   : "INACTIVE - CURVES HIDDEN";

   string dashboard =
      "BVM BTC DYNAMIC PRICE RANGE EA V3.0\n"
      "========================================\n"
      "Symbol: "+Symbol()+"\n"
      "Calculation Timeframe: M1\n"
      "Last Closed Price: "+DoubleToString(price,Digits)+"\n"
      "========================================\n"
      "EMA 30: "+DoubleToString(
         iMA(Symbol(),TimeFrame,EMA30Period,0,
             MODE_EMA,PRICE_CLOSE,1),Digits)+"\n"
      "EMA 30 Angle: "+DoubleToString(currentAngle,2)+" degrees\n"
      "Maximum Absolute Angle: "+DoubleToString(MaxEMAAngle,2)+" degrees\n"
      "Range Filter: "+filterStatus+"\n"
      "========================================\n"
      "$500 RANGE\n"
      "Direction: "+DirectionText(R500.direction)+"\n"
      "HIGH: "+DoubleToString(R500.highest,Digits)+"\n"
      "LOW: "+DoubleToString(R500.lowest,Digits)+"\n"
      "MID: "+DoubleToString(R500.midpoint,Digits)+"\n"
      "----------------------------------------\n"
      "$1000 RANGE\n"
      "Direction: "+DirectionText(R1000.direction)+"\n"
      "HIGH: "+DoubleToString(R1000.highest,Digits)+"\n"
      "LOW: "+DoubleToString(R1000.lowest,Digits)+"\n"
      "MID: "+DoubleToString(R1000.midpoint,Digits)+"\n"
      "----------------------------------------\n"
      "$2000 RANGE\n"
      "Direction: "+DirectionText(R2000.direction)+"\n"
      "HIGH: "+DoubleToString(R2000.highest,Digits)+"\n"
      "LOW: "+DoubleToString(R2000.lowest,Digits)+"\n"
      "MID: "+DoubleToString(R2000.midpoint,Digits)+"\n"
      "========================================\n"
      "Historical Bars: "+IntegerToString(count)+"\n"
      "Curve Display Bars: "+IntegerToString(DisplayBars);

   Comment(dashboard);

   // Alerts only for latest closed candle
   if(sendAlerts && EnableAlerts)
   {
      if(R500.reversal)
         Alert(Symbol()," M1: $500 reversal confirmed");

      if(R1000.reversal)
         Alert(Symbol()," M1: $1000 reversal confirmed");

      if(R2000.reversal)
         Alert(Symbol()," M1: $2000 reversal confirmed");
   }

   ChartRedraw();
}

//====================================================================
// INITIALIZATION
//====================================================================

int OnInit()
{
   if(Gap500 <= 0 || Gap1000 <= 0 || Gap2000 <= 0 ||
      EMA30Period <= 0 || EMA200Period <= 0 ||
      AngleLookback <= 0 || ATRPeriod <= 0 ||
      HistoryBars <= DisplayBars ||
      DisplayBars < 3 || MaxEMAAngle <= 0)
   {
      Print("BVM: Invalid input settings.");
      return INIT_PARAMETERS_INCORRECT;
   }

   RebuildHistory(false);

   LastClosedBar = iTime(Symbol(),TimeFrame,1);

   return INIT_SUCCEEDED;
}

//====================================================================
// MAIN TICK
//====================================================================

void OnTick()
{
   datetime closedBar = iTime(
      Symbol(),
      TimeFrame,
      1
   );

   if(closedBar <= 0)
      return;

   // Recalculate only after a new candle closes
   if(closedBar != LastClosedBar)
   {
      LastClosedBar = closedBar;

      RebuildHistory(true);
   }
}

//====================================================================
// DEINITIALIZATION
//====================================================================

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0,"BVM_");

   Comment("");

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| END BVM BTC DYNAMIC PRICE RANGE EA V3.0                           |
//+------------------------------------------------------------------+
