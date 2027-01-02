//+------------------------------------------------------------------+
//|                                           V_Small_Dashboard.mqh |
//|                       V_EMAMULTIPLE_SMALL_LOTS DASHBOARD MODULE |
//+------------------------------------------------------------------+
#property strict

//====================================================================
// 1. DASHBOARD UI HELPER FUNCTIONS
//====================================================================
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CreateDashboardPanel(string name, int x, int y, int width, int height, color background)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x+10);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
      ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, background);
      ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clrDimGray);
       ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 100);
      return;
     }
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 100);
   if((color)ObjectGetInteger(0, name, OBJPROP_BGCOLOR) != background)
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, background);
   if((int)ObjectGetInteger(0, name, OBJPROP_XSIZE) != width)
      ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
   if((int)ObjectGetInteger(0, name, OBJPROP_YSIZE) != height)
      ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
  }


//|                                                                  |
//+------------------------------------------------------------------+
void CreateDashboardLabel(string name, string text, int x, int y, int fontSize, color textColor)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 105);
      return;
     }
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 105);
   if(ObjectGetString(0, name, OBJPROP_TEXT) != text)
      ObjectSetString(0, name, OBJPROP_TEXT, text);
   if((color)ObjectGetInteger(0, name, OBJPROP_COLOR) != textColor)
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
  }

//+------------------------------------------------------------------+
//| CreateDashboardButton: Creates or updates an interactive button  |
//+------------------------------------------------------------------+
void CreateDashboardButton(string name, string text, int x, int y, int width, int height, color bgColor, color textColor, color borderColor)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
      ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgColor);
      ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, borderColor);
      ObjectSetInteger(0, name, OBJPROP_STATE, false);
       ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 100);
      return;
     }

   if((int)ObjectGetInteger(0, name, OBJPROP_XDISTANCE) != x)
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   if((int)ObjectGetInteger(0, name, OBJPROP_YDISTANCE) != y)
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   if((int)ObjectGetInteger(0, name, OBJPROP_XSIZE) != width)
      ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
   if((int)ObjectGetInteger(0, name, OBJPROP_YSIZE) != height)
      ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
   if(ObjectGetString(0, name, OBJPROP_TEXT) != text)
      ObjectSetString(0, name, OBJPROP_TEXT, text);
   if((color)ObjectGetInteger(0, name, OBJPROP_COLOR) != textColor)
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
   if((color)ObjectGetInteger(0, name, OBJPROP_BGCOLOR) != bgColor)
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgColor);
   if((color)ObjectGetInteger(0, name, OBJPROP_BORDER_COLOR) != borderColor)
      ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, borderColor);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
  }


//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CreateLeftLivePanel(string name,int x,int y,int width,int height,color background)
  {
   if(ObjectFind(0,name)<0)
     {
      ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,name,OBJPROP_BACK,false);
      ObjectSetInteger(0,name,OBJPROP_ZORDER,100);
      ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
      ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
      ObjectSetInteger(0,name,OBJPROP_XSIZE,width);
      ObjectSetInteger(0,name,OBJPROP_YSIZE,height);
      ObjectSetInteger(0,name,OBJPROP_BGCOLOR,background);
      ObjectSetInteger(0,name,OBJPROP_BORDER_TYPE,BORDER_FLAT);
      ObjectSetInteger(0,name,OBJPROP_COLOR,clrDimGray);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      return;
     }
   ObjectSetInteger(0,name,OBJPROP_ZORDER,100);
   if((color)ObjectGetInteger(0,name,OBJPROP_BGCOLOR) != background)
      ObjectSetInteger(0,name,OBJPROP_BGCOLOR,background);
   if((int)ObjectGetInteger(0,name,OBJPROP_YDISTANCE) != y)
      ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   if((int)ObjectGetInteger(0,name,OBJPROP_XSIZE) != width)
      ObjectSetInteger(0,name,OBJPROP_XSIZE,width);
   if((int)ObjectGetInteger(0,name,OBJPROP_YSIZE) != height)
      ObjectSetInteger(0,name,OBJPROP_YSIZE,height);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CreateLeftLiveLabel(string name,string text,int x,int y,int fontSize,color textColor,string font="Consolas")
  {
   if(ObjectFind(0,name)<0)
     {
      ObjectCreate(0,name,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
      ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
      ObjectSetString(0,name,OBJPROP_TEXT,text);
      ObjectSetString(0,name,OBJPROP_FONT,font);
      ObjectSetInteger(0,name,OBJPROP_FONTSIZE,fontSize);
      ObjectSetInteger(0,name,OBJPROP_COLOR,textColor);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,name,OBJPROP_BACK,false);
      ObjectSetInteger(0,name,OBJPROP_ZORDER,105);
      return;
     }
   ObjectSetInteger(0,name,OBJPROP_ZORDER,105);
   if(ObjectGetString(0,name,OBJPROP_TEXT) != text)
      ObjectSetString(0,name,OBJPROP_TEXT,text);
   if((color)ObjectGetInteger(0,name,OBJPROP_COLOR) != textColor)
      ObjectSetInteger(0,name,OBJPROP_COLOR,textColor);
   if((int)ObjectGetInteger(0,name,OBJPROP_XDISTANCE) != x)
      ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   if((int)ObjectGetInteger(0,name,OBJPROP_YDISTANCE) != y)
      ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   if((int)ObjectGetInteger(0,name,OBJPROP_FONTSIZE) != fontSize)
      ObjectSetInteger(0,name,OBJPROP_FONTSIZE,fontSize);
   if(ObjectGetString(0,name,OBJPROP_FONT) != font)
      ObjectSetString(0,name,OBJPROP_FONT,font);
  }


void CreateTopCenterButton(string name, string text, int x, int y, int width, int height, color bgColor, color textColor, color borderColor, string tooltip = "", ENUM_BASE_CORNER corner = CORNER_LEFT_UPPER)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, corner);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
      ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
      int targetFontSize = (height <= 28) ? 7 : ((width < 115) ? 8 : 9);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, targetFontSize);
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgColor);
      ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, borderColor);
      ObjectSetInteger(0, name, OBJPROP_STATE, false);
       // LIVE 9021: Top-center OBJ_BUTTONs must be non-selectable so MT4 Visual Tester clicks toggle OBJPROP_STATE instead of selecting/dragging.
       ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 5002);
      if(tooltip != "")
         ObjectSetString(0, name, OBJPROP_TOOLTIP, tooltip);
      return;
     }

// Always guarantee top priority display on visible layers
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 5002);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   if((ENUM_BASE_CORNER)ObjectGetInteger(0, name, OBJPROP_CORNER) != corner)
      ObjectSetInteger(0, name, OBJPROP_CORNER, corner);

   int targetFontSize = (height <= 28) ? 7 : ((width < 115) ? 8 : 9);
   if((int)ObjectGetInteger(0, name, OBJPROP_FONTSIZE) != targetFontSize)
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, targetFontSize);

   if((int)ObjectGetInteger(0, name, OBJPROP_XDISTANCE) != x)
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   if((int)ObjectGetInteger(0, name, OBJPROP_YDISTANCE) != y)
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   if((int)ObjectGetInteger(0, name, OBJPROP_XSIZE) != width)
      ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
   if((int)ObjectGetInteger(0, name, OBJPROP_YSIZE) != height)
      ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
   if(ObjectGetString(0, name, OBJPROP_TEXT) != text)
      ObjectSetString(0, name, OBJPROP_TEXT, text);
   if((color)ObjectGetInteger(0, name, OBJPROP_COLOR) != textColor)
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
   if((color)ObjectGetInteger(0, name, OBJPROP_BGCOLOR) != bgColor)
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgColor);
   if((color)ObjectGetInteger(0, name, OBJPROP_BORDER_COLOR) != borderColor)
      ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, borderColor);
   if(tooltip != "" && ObjectGetString(0, name, OBJPROP_TOOLTIP) != tooltip)
      ObjectSetString(0, name, OBJPROP_TOOLTIP, tooltip);
  }


//====================================================================
// 2. OBJECT CLEANUP AND DELETION FUNCTIONS
//====================================================================
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void DeleteOurObjects(bool keepDayEqVLines = false)
  {
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string name = ObjectName(0, i, -1, -1);
      if(StringFind(name, PREFIX, 0) == 0)
        {
         if(keepDayEqVLines && StringFind(name, PREFIX + "DEQ_VLINE_", 0) == 0)
            continue;
         ObjectDelete(0, name);
        }
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void DeleteDashboardObjects()
  {
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string name = ObjectName(0, i, -1, -1);
      if(StringFind(name, DASH_PREFIX, 0) == 0)
         ObjectDelete(0, name);
     }
  }


void DeleteTopCenterGapObjects()
  {
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string name = ObjectName(0, i, -1, -1);
      if(StringFind(name, TOP_CENTER_GAP_PREFIX, 0) == 0)
         ObjectDelete(0, name);
     }
   g_lastTopGapTooltip = "";
  }


//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void DeleteLeftLiveOrdersDashboardObjects(bool keepDayEqTarget = false)
  {
   int total=ObjectsTotal(0,-1,-1);
   for(int i=total-1; i>=0; i--)
     {
      string name=ObjectName(0,i,-1,-1);
      if(StringFind(name,LEFT_LIVE_PREFIX,0)==0)
        {
         if(keepDayEqTarget && (StringFind(name, "DEQTGT", 0) >= 0 || StringFind(name, "DEQINFO", 0) >= 0))
            continue;
         ObjectDelete(0,name);
        }
     }
  }



//====================================================================
// 3. MOMENTUM BACKGROUND & TOP WARNING / TIME DISPLAYS
//====================================================================
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void UpdateMomentumBackground()
  {
// Minimized: Disabled to eliminate expensive chart rectangle creation on every tick
   return;
  }
//+------------------------------------------------------------------+


//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
#define TOP_STATS_PREFIX "SSL_TOP_STATS_"

void DeleteTopCenterStatsStripObjects()
  {
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string name = ObjectName(0, i, -1, -1);
      if(StringFind(name, TOP_STATS_PREFIX, 0) == 0)
         ObjectDelete(0, name);
     }
  }

void CreateOrUpdateTopStatCard(string key, string title, string value, int x, int y, int w, int h,
                               color bgClr, color brdClr, color titleClr, color valClr, string tooltip)
  {
   string pnl = TOP_STATS_PREFIX + key + "_PNL";
   string lbl = TOP_STATS_PREFIX + key + "_LBL";
   string val = TOP_STATS_PREFIX + key + "_VAL";
   int midX   = x + (w / 2);

   if(ObjectFind(0, pnl) < 0)
     {
      if(ObjectCreate(0, pnl, OBJ_RECTANGLE_LABEL, 0, 0, 0))
        {
         ObjectSetInteger(0, pnl, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, pnl, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, pnl, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, pnl, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, pnl, OBJPROP_BACK, false);
         ObjectSetInteger(0, pnl, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, pnl, OBJPROP_ZORDER, 5003);
        }
     }
   if(ObjectFind(0, pnl) >= 0)
     {
      if((ENUM_BASE_CORNER)ObjectGetInteger(0, pnl, OBJPROP_CORNER) != CORNER_LEFT_UPPER)
         ObjectSetInteger(0, pnl, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      if((int)ObjectGetInteger(0, pnl, OBJPROP_XDISTANCE) != x)
         ObjectSetInteger(0, pnl, OBJPROP_XDISTANCE, x);
      if((int)ObjectGetInteger(0, pnl, OBJPROP_YDISTANCE) != y)
         ObjectSetInteger(0, pnl, OBJPROP_YDISTANCE, y);
      if((int)ObjectGetInteger(0, pnl, OBJPROP_XSIZE) != w)
         ObjectSetInteger(0, pnl, OBJPROP_XSIZE, w);
      if((int)ObjectGetInteger(0, pnl, OBJPROP_YSIZE) != h)
         ObjectSetInteger(0, pnl, OBJPROP_YSIZE, h);
      if((color)ObjectGetInteger(0, pnl, OBJPROP_BGCOLOR) != bgClr)
         ObjectSetInteger(0, pnl, OBJPROP_BGCOLOR, bgClr);
      if((color)ObjectGetInteger(0, pnl, OBJPROP_COLOR) != brdClr)
         ObjectSetInteger(0, pnl, OBJPROP_COLOR, brdClr);
      if(ObjectGetString(0, pnl, OBJPROP_TOOLTIP) != tooltip)
         ObjectSetString(0, pnl, OBJPROP_TOOLTIP, tooltip);
      ObjectSetInteger(0, pnl, OBJPROP_ZORDER, 5003);
     }

   if(ObjectFind(0, lbl) < 0)
     {
      if(ObjectCreate(0, lbl, OBJ_LABEL, 0, 0, 0))
        {
         ObjectSetInteger(0, lbl, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, lbl, OBJPROP_ANCHOR, ANCHOR_UPPER);
         ObjectSetInteger(0, lbl, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, lbl, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, lbl, OBJPROP_BACK, false);
         ObjectSetString(0,  lbl, OBJPROP_FONT, "Arial");
         ObjectSetInteger(0, lbl, OBJPROP_FONTSIZE, 6);
         ObjectSetInteger(0, lbl, OBJPROP_ZORDER, 5004);
        }
     }
   if(ObjectFind(0, lbl) >= 0)
     {
      if((int)ObjectGetInteger(0, lbl, OBJPROP_XDISTANCE) != midX)
         ObjectSetInteger(0, lbl, OBJPROP_XDISTANCE, midX);
      if((int)ObjectGetInteger(0, lbl, OBJPROP_YDISTANCE) != (y + 2))
         ObjectSetInteger(0, lbl, OBJPROP_YDISTANCE, y + 2);
      if(ObjectGetString(0, lbl, OBJPROP_TEXT) != title)
         ObjectSetString(0, lbl, OBJPROP_TEXT, title);
      if((color)ObjectGetInteger(0, lbl, OBJPROP_COLOR) != titleClr)
         ObjectSetInteger(0, lbl, OBJPROP_COLOR, titleClr);
      if(ObjectGetString(0, lbl, OBJPROP_TOOLTIP) != tooltip)
         ObjectSetString(0, lbl, OBJPROP_TOOLTIP, tooltip);
      ObjectSetInteger(0, lbl, OBJPROP_ZORDER, 5004);
     }

   if(ObjectFind(0, val) < 0)
     {
      if(ObjectCreate(0, val, OBJ_LABEL, 0, 0, 0))
        {
         ObjectSetInteger(0, val, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, val, OBJPROP_ANCHOR, ANCHOR_UPPER);
         ObjectSetInteger(0, val, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, val, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, val, OBJPROP_BACK, false);
         ObjectSetString(0,  val, OBJPROP_FONT, "Arial Bold");
         ObjectSetInteger(0, val, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, val, OBJPROP_ZORDER, 5004);
        }
     }
   if(ObjectFind(0, val) >= 0)
     {
      if(ObjectGetString(0, val, OBJPROP_FONT) != "Arial Bold")
         ObjectSetString(0, val, OBJPROP_FONT, "Arial Bold");
      if((int)ObjectGetInteger(0, val, OBJPROP_XDISTANCE) != midX)
         ObjectSetInteger(0, val, OBJPROP_XDISTANCE, midX);
      if((int)ObjectGetInteger(0, val, OBJPROP_YDISTANCE) != (y + 11))
         ObjectSetInteger(0, val, OBJPROP_YDISTANCE, y + 11);
      if(ObjectGetString(0, val, OBJPROP_TEXT) != value)
         ObjectSetString(0, val, OBJPROP_TEXT, value);
      if((color)ObjectGetInteger(0, val, OBJPROP_COLOR) != valClr)
         ObjectSetInteger(0, val, OBJPROP_COLOR, valClr);
      if(ObjectGetString(0, val, OBJPROP_TOOLTIP) != tooltip)
         ObjectSetString(0, val, OBJPROP_TOOLTIP, tooltip);
      ObjectSetInteger(0, val, OBJPROP_ZORDER, 5004);
     }
  }

void UpdateTopCenterStatsStrip(int x, int y, int height, int gap)
  {
   if(!InpShowTopBarBalEqLots || IsOptimization())
     {
      DeleteTopCenterStatsStripObjects();
      return;
     }

   int prevTkt = OrderTicket();
   int    buyCnt = 0, sellCnt = 0;
   double buyLots = 0.0, sellLots = 0.0;
   double buyPL = 0.0, sellPL = 0.0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol())
         continue;
      int ot = OrderType();
      if(ot == OP_BUY)
        {
         buyCnt++;
         buyLots += OrderLots();
         buyPL   += (OrderProfit() + OrderSwap() + OrderCommission());
        }
      else if(ot == OP_SELL)
        {
         sellCnt++;
         sellLots += OrderLots();
         sellPL   += (OrderProfit() + OrderSwap() + OrderCommission());
        }
     }
   if(prevTkt > 0 && !OrderSelect(prevTkt, SELECT_BY_TICKET))
      prevTkt = 0;

   double bal    = AccountBalance();
   double eq     = AccountEquity();
   double flt    = eq - bal;
   double fMar   = AccountFreeMargin();
   double mLvl   = (AccountMargin() > 0.0) ? (eq / AccountMargin() * 100.0) : 0.0;
   double netLot = buyLots - sellLots;

   string balStr  = (bal < 0.0) ? StringFormat("-$%.2f", MathAbs(bal)) : StringFormat("$%.2f", bal);
   string eqStr   = (eq  < 0.0) ? StringFormat("-$%.2f", MathAbs(eq))  : StringFormat("$%.2f", eq);
   string sellTitle = StringFormat("SELL (%d)", sellCnt);
   string buyTitle  = StringFormat("BUY (%d)",  buyCnt);
   string sellStr   = StringFormat("%.2f", sellLots);
   string buyStr    = StringFormat("%.2f", buyLots);
   string fltSign = (flt >= 0.0) ? "+" : "-";
   string netStr  = (MathAbs(netLot) < 0.0001) ? "BALANCED" : StringFormat("%s%.2fL", (netLot > 0.0 ? "BUY +" : "SELL +"), MathAbs(netLot));

   string tip = StringFormat("Account #%d | Balance: %s | Equity: %s | Float: %s$%.2f | Free Margin: $%.2f | Margin Lvl: %.1f%% | SELL: %.2fL (%d ord, %s$%.2f) | BUY: %.2fL (%d ord, %s$%.2f) | Net: %s",
                             AccountNumber(), balStr, eqStr, fltSign, MathAbs(flt), fMar, mLvl,
                             sellLots, sellCnt, (sellPL >= 0.0 ? "+" : "-"), MathAbs(sellPL),
                             buyLots,  buyCnt,  (buyPL  >= 0.0 ? "+" : "-"), MathAbs(buyPL),
                             netStr);

   int wBal = 94, wEq = 94, wSell = 92, wBuy = 92;
   int cx = x;
   CreateOrUpdateTopStatCard("BAL",  "BALANCE",  balStr,  cx, y, wBal,  height, C'22,74,128', C'95,180,255', C'210,235,255', clrWhite, tip); cx += wBal  + gap;
   CreateOrUpdateTopStatCard("EQ",   "EQUITY",   eqStr,   cx, y, wEq,   height, C'145,102,12', clrGold,      C'255,240,180', clrWhite, tip); cx += wEq   + gap;
   CreateOrUpdateTopStatCard("SELL", sellTitle,  sellStr, cx, y, wSell, height, C'128,28,32', clrTomato,     C'255,215,210', clrWhite, tip); cx += wSell + gap;
   CreateOrUpdateTopStatCard("BUY",  buyTitle,   buyStr,  cx, y, wBuy,  height, C'18,98,52',  clrLime,       C'205,255,215', clrWhite, tip);
  }

void DeleteTopCenterDubaiTimeObjects()
  {
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string name = ObjectName(0, i, -1, -1);
      if((StringFind(name, TOP_CENTER_DUBAI_PREFIX, 0) == 0 && StringFind(name, "NO_MANUAL", 0) < 0) || StringFind(name, TOP_CENTER_GAP_PREFIX, 0) == 0)
         ObjectDelete(0, name);
     }
   g_lastTopDubaiUpdateMs  = 0;
   g_topDubaiLegacyCleaned = false;
   g_lastTopDubaiTooltip   = "";
   g_lastTopGapTooltip     = "";
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CreateTopCenterDubaiLabel(string name, string text, int x, int y, int fontSize, color textColor, string font = "Consolas", ENUM_BASE_CORNER corner = CORNER_LEFT_UPPER)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, corner);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_UPPER);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 5001);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetString(0, name, OBJPROP_FONT, font);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      return;
     }
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 5001);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   if((ENUM_BASE_CORNER)ObjectGetInteger(0, name, OBJPROP_CORNER) != corner)
      ObjectSetInteger(0, name, OBJPROP_CORNER, corner);
   if(ObjectGetString(0, name, OBJPROP_TEXT) != text)
      ObjectSetString(0, name, OBJPROP_TEXT, text);
   if((color)ObjectGetInteger(0, name, OBJPROP_COLOR) != textColor)
      ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
   if((int)ObjectGetInteger(0, name, OBJPROP_XDISTANCE) != x)
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   if((int)ObjectGetInteger(0, name, OBJPROP_YDISTANCE) != y)
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   if((int)ObjectGetInteger(0, name, OBJPROP_FONTSIZE) != fontSize)
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   if((ENUM_ANCHOR_POINT)ObjectGetInteger(0, name, OBJPROP_ANCHOR) != ANCHOR_UPPER)
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_UPPER);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void UpdateNoManualWarningDisplay(int chartWidth, int leftEnd, int rightStart, int topRowRightX = 0)
  {
   ObjectDelete(0, TOP_CENTER_DUBAI_PREFIX + "NO_MANUAL"); // Clean legacy object name if present
   if(!ShowTopCenterNoManualWarning)
     {
      ObjectDelete(0, NO_MANUAL_WARN_NAME);
      return;
     }

   int warnMidX = 0;
   int warnY    = (InpNoManualWarningCustomY > 0) ? InpNoManualWarningCustomY : MathMin(LeftDashboardY, DashboardTopGap);

   switch(InpNoManualWarningPosition)
     {
      case WARN_POS_RIGHT_UPPER_CORNER:
        {
         warnMidX = chartWidth - 130;
         break;
        }
      case WARN_POS_ABOVE_RIGHT_DASH:
        {
         int rW = (ShowDashboard && ObjectFind(0, DASH_PREFIX + "HEADER") >= 0)
                  ? (int)ObjectGetInteger(0, DASH_PREFIX + "HEADER", OBJPROP_XSIZE)
                  : MathMax(DashboardWidth, 375);
         warnMidX = rightStart + (rW / 2);
         if(InpNoManualWarningCustomY <= 0)
            warnY = MathMax(2, DashboardTopGap - 18);
         break;
        }
      case WARN_POS_TOP_CENTER:
        {
         warnMidX = (leftEnd + rightStart) / 2;
         break;
        }
      case WARN_POS_CUSTOM:
        {
         warnMidX = InpNoManualWarningCustomX;
         warnY    = InpNoManualWarningCustomY;
         break;
        }
      case WARN_POS_RIGHT_SIDE:
      default:
        {
         if(!g_dashboardsUserHidden && (rightStart - leftEnd) < 460)
           {
            int rW = (ShowDashboard && ObjectFind(0, DASH_PREFIX + "HEADER") >= 0)
                     ? (int)ObjectGetInteger(0, DASH_PREFIX + "HEADER", OBJPROP_XSIZE)
                     : MathMax(DashboardWidth, 375);
            warnMidX = rightStart + (rW / 2);
            warnY    = 4;
           }
         else
           {
            // Right Side: Anchored cleanly to the left of the Right Dashboard on top row (y=20)
            warnMidX = rightStart - 120;
            if(warnMidX < leftEnd + 120)
               warnMidX = leftEnd + 120;
            if(topRowRightX > 0 && (warnMidX - 140) < (topRowRightX + 8))
              {
               warnY    = MathMin(LeftDashboardY, DashboardTopGap) + 30;
               warnMidX = MathMax(155, MathMin(rightStart - 155, chartWidth - 155));
              }
           }
         break;
        }
     }

   string warnText  = InpTopCenterNoManualText;
   color  warnColor = C'255,45,45'; // Vivid Bright Red
   CreateTopCenterDubaiLabel(NO_MANUAL_WARN_NAME, warnText, warnMidX, warnY, 9, warnColor, "Arial Black");
   ObjectSetString(0, NO_MANUAL_WARN_NAME, OBJPROP_TOOLTIP, "WARNING: Do NOT place manual orders! Manual trading causes EA hedging calculations to desynchronize and result in losses.");
  }

//+------------------------------------------------------------------+
//| RenderSslMomToggleButton                                         |
//| Renders top toolbar SHOW SSL/MOM / HIDE SSL/MOM chart button.    |
//+------------------------------------------------------------------+
void RenderSslMomToggleButton(int btnX, int btnY, int btnW, int btnH)
  {
   if(!ShowSslMomToggleButton)
     {
      ObjectDelete(0, BTN_TOP_SSL_MOM_TOGGLE);
      return;
     }

   string txt = g_sslMomIconsUserHidden ? "SHOW SSL/MOM" : "HIDE SSL/MOM";
   color  bg  = g_sslMomIconsUserHidden ? C'18,105,175' : C'35,50,75';
   color  brd = g_sslMomIconsUserHidden ? clrAqua : C'85,125,175';
   string tip = g_sslMomIconsUserHidden
                ? "SSL & MOM icons are HIDDEN. Click to SHOW SSL and MOM icons on chart."
                : "SSL & MOM icons are VISIBLE. Click to HIDE SSL and MOM icons on chart.";

   CreateTopCenterButton(BTN_TOP_SSL_MOM_TOGGLE, txt, btnX, btnY, btnW, btnH, bg, clrWhite, brd, tip);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void RenderTopOrderModeBadge(int x, int y, int width, int height, ENUM_BASE_CORNER corner = CORNER_LEFT_UPPER)
  {
   string pnlName = PREFIX + "ORDER_MODE_BADGE_PANEL";
   string txtName = PREFIX + "ORDER_MODE_BADGE_TEXT";
   bool   onlySpk = InpOnlySpikeOrders;
   string txt     = onlySpk ? "ONLY SPIKE ORDERS" : "ALL ORDERS";
   color  bg      = onlySpk ? C'120,42,5' : C'16,72,38';
   color  brd     = onlySpk ? clrOrange : clrLimeGreen;
   color  fg      = onlySpk ? clrGold : clrLime;
   int    brdW    = onlySpk ? 2 : 1;
   string tip     = onlySpk
                    ? "Order Mode: ONLY SPIKE ORDERS (SPIKE, FALL, HIKE, RISE, SPK_REV_*, M7_*). All other entries blocked."
                    : "Order Mode: ALL ORDERS enabled (standard EA rules).";

   if(ObjectFind(0, pnlName) < 0)
     {
      if(ObjectCreate(0, pnlName, OBJ_RECTANGLE_LABEL, 0, 0, 0))
        {
         ObjectSetInteger(0, pnlName, OBJPROP_CORNER, corner);
         ObjectSetInteger(0, pnlName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, pnlName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, pnlName, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, pnlName, OBJPROP_BACK, false);
        }
     }
   if(ObjectFind(0, pnlName) >= 0)
     {
      if((ENUM_BASE_CORNER)ObjectGetInteger(0, pnlName, OBJPROP_CORNER) != corner)
         ObjectSetInteger(0, pnlName, OBJPROP_CORNER, corner);
      ObjectSetInteger(0, pnlName, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, pnlName, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, pnlName, OBJPROP_XSIZE, width);
      ObjectSetInteger(0, pnlName, OBJPROP_YSIZE, height);
      ObjectSetInteger(0, pnlName, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, pnlName, OBJPROP_COLOR, brd);
      ObjectSetInteger(0, pnlName, OBJPROP_WIDTH, brdW);
      ObjectSetInteger(0, pnlName, OBJPROP_ZORDER, 5100);
      ObjectSetString(0, pnlName, OBJPROP_TOOLTIP, tip);
     }

   if(ObjectFind(0, txtName) < 0)
     {
      if(ObjectCreate(0, txtName, OBJ_LABEL, 0, 0, 0))
        {
         ObjectSetInteger(0, txtName, OBJPROP_CORNER, corner);
         ObjectSetInteger(0, txtName, OBJPROP_ANCHOR, ANCHOR_CENTER);
         ObjectSetInteger(0, txtName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, txtName, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, txtName, OBJPROP_BACK, false);
         ObjectSetString(0, txtName, OBJPROP_FONT, "Arial Black");
        }
     }
   if(ObjectFind(0, txtName) >= 0)
     {
      int txtY = (corner == CORNER_LEFT_LOWER) ? (y - (height / 2)) : (y + (height / 2));
      if((ENUM_BASE_CORNER)ObjectGetInteger(0, txtName, OBJPROP_CORNER) != corner)
         ObjectSetInteger(0, txtName, OBJPROP_CORNER, corner);
      ObjectSetString(0, txtName, OBJPROP_TEXT, txt);
      ObjectSetInteger(0, txtName, OBJPROP_XDISTANCE, x + (width / 2));
      ObjectSetInteger(0, txtName, OBJPROP_YDISTANCE, txtY);
      ObjectSetInteger(0, txtName, OBJPROP_FONTSIZE, onlySpk ? 7 : 8);
      ObjectSetInteger(0, txtName, OBJPROP_COLOR, fg);
      ObjectSetInteger(0, txtName, OBJPROP_ZORDER, 5101);
      ObjectSetString(0, txtName, OBJPROP_TOOLTIP, tip);
     }
  }

void UpdateTopCenterDubaiTimeDisplay(bool force = false)
  {
   if(g_dashboardsUserHidden && !force)
      return;

   bool isVisTester   = (IsTesting() && IsVisualMode());
   bool isInstantDemo = (!IsTesting() && IsDemo() && InpDemoInstantDashboard);
   static uint s_lastTopCenterMs = 0;
   static datetime s_lastTopCenterSec = 0;
   datetime nowTopSec = TimeCurrent();
   uint nowTopMs = GetTickCount();
   if(!force && !isInstantDemo)
     {
      if(isVisTester)
        {
         if(!InpTesterInstantDashboard && InpTesterDashboardIntervalSec > 0 &&
            s_lastTopCenterSec > 0 && nowTopSec >= s_lastTopCenterSec &&
            (nowTopSec - s_lastTopCenterSec) < InpTesterDashboardIntervalSec)
            return;
        }
      else
        {
         uint topInterval = (uint)MathMax(500, DashboardUpdateIntervalMs);
         if(s_lastTopCenterMs != 0 && (uint)(nowTopMs - s_lastTopCenterMs) < topInterval)
            return;
        }
     }
   s_lastTopCenterMs  = nowTopMs;
   s_lastTopCenterSec = nowTopSec;

   int chartWidth = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS, 0);
   if(chartWidth <= 0)
      chartWidth = 1400;

// 1. Determine right boundary of Left Dashboard
   int leftEnd = 0;
   if(ShowLeftLiveOrdersDashboard && !g_dashboardsUserHidden && ObjectFind(0, LEFT_LIVE_PREFIX + "HEADER") >= 0)
     {
      int lX = (int)ObjectGetInteger(0, LEFT_LIVE_PREFIX + "HEADER", OBJPROP_XDISTANCE);
      int lW = (int)ObjectGetInteger(0, LEFT_LIVE_PREFIX + "HEADER", OBJPROP_XSIZE);
      leftEnd = lX + lW;
     }
   else
      if(ShowLeftLiveOrdersDashboard && !g_dashboardsUserHidden)
        {
         leftEnd = LeftDashboardX + 415;
        }

// 2. Determine left boundary of Right Dashboard
   int rightStart = chartWidth;
   if(ShowDashboard && !g_dashboardsUserHidden && ObjectFind(0, DASH_PREFIX + "HEADER") >= 0)
     {
      int rX      = (int)ObjectGetInteger(0, DASH_PREFIX + "HEADER", OBJPROP_XDISTANCE);
      int rW      = (int)ObjectGetInteger(0, DASH_PREFIX + "HEADER", OBJPROP_XSIZE);
      int rCorner = (int)ObjectGetInteger(0, DASH_PREFIX + "HEADER", OBJPROP_CORNER);
      if(rCorner == CORNER_RIGHT_UPPER)
         rightStart = chartWidth - (rX + rW);
      else
         rightStart = rX;
     }
   else
      if(ShowDashboard && !g_dashboardsUserHidden)
        {
         int rW = MathMax(DashboardWidth, 355);
         rightStart = chartWidth - (DashboardRightGap + 10 + rW);
        }

// Update warning message position (avoid colliding with top-row Bal/Eq/Lots strip)
   int estTopBtnsEnd = 10 + (ShowDashboardToggleButton ? 116 : 0) + (ShowSslMomToggleButton ? 104 : 0) + 248;
   int estTopRowEnd  = (InpShowTopBarBalEqLots && estTopBtnsEnd + 4 + 384 <= rightStart - 6) ? (estTopBtnsEnd + 4 + 384) : estTopBtnsEnd;
   UpdateNoManualWarningDisplay(chartWidth, leftEnd, rightStart, estTopRowEnd);

   if(!ShowTopCenterDubaiTime)
     {
      DeleteTopCenterDubaiTimeObjects();
      int fbW = 112, fbH = 26, fbGap = 4, sslW = 100, modeW = 116;
      int rowX = 10;
      int fbY  = MathMin(LeftDashboardY, DashboardTopGap);
      if(ShowDashboardToggleButton)
        {
         string fbText = g_dashboardsUserHidden ? "SHOW DASHBOARD" : "HIDE DASHBOARD";
         color  fbBg   = g_dashboardsUserHidden ? C'18,105,175' : C'35,50,75';
         color  fbBrd  = g_dashboardsUserHidden ? clrAqua : C'85,125,175';
         string fbTip  = g_dashboardsUserHidden ? "Dashboards are HIDDEN. Click to SHOW Left & Right Dashboards." : "Dashboards are VISIBLE. Click to HIDE Left & Right Dashboards.";
         CreateTopCenterButton(BTN_TOP_DASHBOARD_TOGGLE, fbText, rowX, fbY, fbW, fbH, fbBg, clrWhite, fbBrd, fbTip);
         rowX += fbW + fbGap;
        }
      RenderSslMomToggleButton(rowX, fbY, sslW, fbH);
      if(ShowSslMomToggleButton)
         rowX += sslW + fbGap;
      if(rowX + 248 <= rightStart - 6)
        {
         UpdateManualOrderButtons(rowX, fbY, fbH, fbGap);
         int statsX = rowX + 248 + fbGap;
         if(statsX + 384 <= rightStart - 6)
            UpdateTopCenterStatsStrip(statsX, fbY, fbH, fbGap);
         else
            UpdateTopCenterStatsStrip(10, fbY + fbH + 4, fbH, fbGap);
        }
      else
        {
         UpdateManualOrderButtons(10, fbY + fbH + 4, fbH, fbGap);
         int statsX = 10 + 248 + fbGap;
         if(statsX + 384 <= rightStart - 6)
            UpdateTopCenterStatsStrip(statsX, fbY + fbH + 4, fbH, fbGap);
         else
            UpdateTopCenterStatsStrip(10, fbY + (fbH + 4) * 2, fbH, fbGap);
        }
      int botStartX = (IsTesting() && !IsOptimization()) ? 194 : 10;
      RenderTopOrderModeBadge(botStartX, 30, modeW, fbH, CORNER_LEFT_LOWER);
      return;
     }

// Throttle UI/gap recalculation so Strategy Tester (especially while paused) runs at full speed
   uint nowMs = GetTickCount();
   uint minInterval = IsTesting() ? 1000 : 500;
   if(!force && !isVisTester && !isInstantDemo && g_lastTopDubaiUpdateMs != 0 && (uint)(nowMs - g_lastTopDubaiUpdateMs) < minInterval)
      return;
   g_lastTopDubaiUpdateMs = nowMs;

   bool showDubaiTimeInBar = ShowTopCenterDubaiTime;

   // LIVE 1019 / RESTORED 1069: Compact top row (DASH, SSL/MOM, BUY, SELL) + bottom-left row (DUBAI TIME, TRADING RUNNING, ALL ORDERS)
   int dubaiWidth   = 148;
   int dubaiHeight  = 26;
   int btnWidth     = 124;
   int btnHeight    = 26;
   int toggleWidth  = (ShowDashboardToggleButton ? 112 : 0);
   int toggleHeight = 26;
   int sslMomWidth  = (ShowSslMomToggleButton ? 100 : 0);
   int sslMomHeight = 26;
   int modeWidth    = 116;
   int gapWidth     = 320;
   int gapHeight    = 26;
   int gapSpacing   = 4;

   int topY      = MathMin(LeftDashboardY, DashboardTopGap);
   int botStartX = (IsTesting() && !IsOptimization()) ? 194 : 10;
   int botY      = 30;
   int dubaiX    = botStartX;
   int dubaiY    = botY;
   int btnX      = botStartX;
   int btnY      = botY;
   int toggleX   = 10;
   int toggleY   = topY;
   int sslMomX   = 10;
   int sslMomY   = topY;
   int gapX      = 10;
   int gapY      = topY;

   // Top row: SHOW DASHBOARD | SHOW SSL/MOM | BUY 0.01 ($500) | SELL 0.01 ($500)
   int curTopX = 10;
   if(ShowDashboardToggleButton)
     {
      toggleX = curTopX;
      curTopX += toggleWidth + gapSpacing;
     }
   if(ShowSslMomToggleButton)
     {
      sslMomX = curTopX;
      curTopX += sslMomWidth + gapSpacing;
     }
   if(curTopX + 248 <= rightStart - 6)
     {
      UpdateManualOrderButtons(curTopX, topY, toggleHeight, gapSpacing);
      int statsX = curTopX + 248 + gapSpacing;
      if(statsX + 384 <= rightStart - 6)
         UpdateTopCenterStatsStrip(statsX, topY, toggleHeight, gapSpacing);
      else
         UpdateTopCenterStatsStrip(10, topY + toggleHeight + 4, toggleHeight, gapSpacing);
     }
   else
     {
      UpdateManualOrderButtons(10, topY + toggleHeight + 4, toggleHeight, gapSpacing);
      int statsX = 10 + 248 + gapSpacing;
      if(statsX + 384 <= rightStart - 6)
         UpdateTopCenterStatsStrip(statsX, topY + toggleHeight + 4, toggleHeight, gapSpacing);
      else
         UpdateTopCenterStatsStrip(10, topY + (toggleHeight + 4) * 2, toggleHeight, gapSpacing);
     }

   if(!showDubaiTimeInBar)
     {
      DeleteTopCenterDubaiTimeObjects();
      btnX = botStartX;
      btnY = botY;
      RenderTopOrderModeBadge(btnX + btnWidth + gapSpacing, botY, modeWidth, btnHeight, CORNER_LEFT_LOWER);
     }
   else
     {
      // Bottom-left row: DUBAI TIME | TRADING RUNNING | ALL ORDERS
      dubaiX = botStartX;
      dubaiY = botY;
      btnX   = dubaiX + dubaiWidth + gapSpacing;
      btnY   = botY;
      DeleteTopCenterGapObjects();
      RenderTopOrderModeBadge(btnX + btnWidth + gapSpacing, botY, modeWidth, dubaiHeight, CORNER_LEFT_LOWER);

      int dubaiMidX = dubaiX + (dubaiWidth / 2);

      // --- BOX 1: DUBAI TIME PANEL (BOTTOM-LEFT) ---
      string dubaiPnlName = TOP_CENTER_DUBAI_PREFIX + "PANEL";
      if(ObjectFind(0, dubaiPnlName) < 0)
        {
         ObjectCreate(0, dubaiPnlName, OBJ_RECTANGLE_LABEL, 0, 0, 0);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_CORNER, CORNER_LEFT_LOWER);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_BACK, false);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_ZORDER, 5000);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_XDISTANCE, dubaiX);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_YDISTANCE, dubaiY);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_XSIZE, dubaiWidth);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_YSIZE, dubaiHeight);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_BGCOLOR, C'20,48,82');
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_COLOR, C'45,95,155');
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_HIDDEN, true);
        }
      else
        {
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_ZORDER, 5000);
         ObjectSetInteger(0, dubaiPnlName, OBJPROP_BACK, false);
         if((ENUM_BASE_CORNER)ObjectGetInteger(0, dubaiPnlName, OBJPROP_CORNER) != CORNER_LEFT_LOWER)
            ObjectSetInteger(0, dubaiPnlName, OBJPROP_CORNER, CORNER_LEFT_LOWER);
         if((int)ObjectGetInteger(0, dubaiPnlName, OBJPROP_XDISTANCE) != dubaiX)
            ObjectSetInteger(0, dubaiPnlName, OBJPROP_XDISTANCE, dubaiX);
         if((int)ObjectGetInteger(0, dubaiPnlName, OBJPROP_YDISTANCE) != dubaiY)
            ObjectSetInteger(0, dubaiPnlName, OBJPROP_YDISTANCE, dubaiY);
         if((int)ObjectGetInteger(0, dubaiPnlName, OBJPROP_XSIZE) != dubaiWidth)
            ObjectSetInteger(0, dubaiPnlName, OBJPROP_XSIZE, dubaiWidth);
         if((int)ObjectGetInteger(0, dubaiPnlName, OBJPROP_YSIZE) != dubaiHeight)
            ObjectSetInteger(0, dubaiPnlName, OBJPROP_YSIZE, dubaiHeight);
         if((color)ObjectGetInteger(0, dubaiPnlName, OBJPROP_BGCOLOR) != C'20,48,82')
            ObjectSetInteger(0, dubaiPnlName, OBJPROP_BGCOLOR, C'20,48,82');
        }

      // Time Calculation (LIVE 1018: update clock text once per minute, not every second)
      static long   s_lastTopDubaiMin = -1;
      static string s_lastTopDubaiClk = "----.--.-- --:--";
      datetime nowServer = TimeCurrent();
      datetime dubaiTime = (nowServer > 0) ? (nowServer + (ServerToDubaiOffsetHours * 3600)) : 0;
      long     dubaiMin  = (dubaiTime > 0) ? (long)(dubaiTime / 60) : -1;
      if(force || dubaiMin != s_lastTopDubaiMin)
        {
         s_lastTopDubaiMin = dubaiMin;
         s_lastTopDubaiClk = (dubaiTime > 0) ? TimeToString(dubaiTime, TIME_DATE|TIME_MINUTES) : "----.--.-- --:--";
        }
      string   clockStr   = s_lastTopDubaiClk;
      string   sessionTag = GetDayStartSessionShortTag();
      string   headerStr  = StringFormat("DUBAI TIME (%s)", sessionTag);
      string   dubaiTooltip = StringFormat("Dubai GST (UTC+4) | Day Reset: %s Dubai | Server Offset: %+dh | Updates every 1 min", sessionTag, ServerToDubaiOffsetHours);

      CreateTopCenterDubaiLabel(TOP_CENTER_DUBAI_PREFIX + "TITLE", headerStr, dubaiMidX, botY - 2,  7, C'175,220,255', "Arial",    CORNER_LEFT_LOWER);
      CreateTopCenterDubaiLabel(TOP_CENTER_DUBAI_PREFIX + "CLOCK", clockStr,  dubaiMidX, botY - 13, 8, clrWhite,       "Consolas", CORNER_LEFT_LOWER);
      if(dubaiTooltip != g_lastTopDubaiTooltip)
        {
         ObjectSetString(0, dubaiPnlName, OBJPROP_TOOLTIP, dubaiTooltip);
         ObjectSetString(0, TOP_CENTER_DUBAI_PREFIX + "TITLE", OBJPROP_TOOLTIP, dubaiTooltip);
         ObjectSetString(0, TOP_CENTER_DUBAI_PREFIX + "CLOCK", OBJPROP_TOOLTIP, dubaiTooltip);
         g_lastTopDubaiTooltip = dubaiTooltip;
        }
     }
// --- BUTTON 1: STATUS BUTTON (BOTTOM-LEFT - SAME ROW AFTER DUBAI TIME) ---
   string topBtnName = BTN_TOP_RESUME_DAY;
   bool   isStopped   = (DayProfitLadderTradingStopped || g_dailyEquityAdverseLossHitToday || !EnableTrading);
   bool   isPaused    = (g_dailyEquityTradingBlocked || TradingHaltedUntilNextFlip || (TradeMonitoringLog != "") || g_manualTradingPaused);

   string topBtnText;
   color  topBtnBg;
   color  topBtnTxt;
   color  topBtnBrd;
   string topBtnTooltip;

   if(isStopped)
     {
      // RED: Trading Stopped
      topBtnText    = "TRADING STOPPED";
      topBtnBg      = C'190,30,30';   // Red
      topBtnTxt     = clrWhite;
      topBtnBrd     = clrWhite;
      topBtnTooltip = "Trading is STOPPED. Click to Resume Trading.";
     }
   else
      if(isPaused)
        {
         // YELLOW: Trading Paused / Waiting
         topBtnText    = "TRADING PAUSED";
         topBtnBg      = C'220,180,20';  // Yellow / Gold
         topBtnTxt     = clrBlack;       // Crisp black text on yellow
         topBtnBrd     = clrGold;
         topBtnTooltip = "Trading is PAUSED. Click to Resume Trading.";
        }
      else
        {
         // GREEN: Trading Running / Active
         topBtnText    = "TRADING RUNNING";
         topBtnBg      = C'22,145,55';   // Vibrant Green
         topBtnTxt     = clrWhite;
         topBtnBrd     = clrLime;
         if(g_lastTradingResumeTime > 0)
            topBtnTooltip = StringFormat("Trading is RUNNING (%s at %s) | Base Equity: $%.2f | Click to PAUSE", g_lastTradingResumeReason, TimeToString(g_lastTradingResumeTime, TIME_MINUTES|TIME_SECONDS), g_dayOpeningBalance);
         else
            topBtnTooltip = "Trading is RUNNING / Active. Click to PAUSE Trading.";
        }

   CreateTopCenterButton(topBtnName, topBtnText, btnX, btnY, btnWidth, btnHeight, topBtnBg, topBtnTxt, topBtnBrd, topBtnTooltip, CORNER_LEFT_LOWER);

// --- BUTTON 2: SHOW/HIDE DASHBOARD BUTTON ---
   if(ShowDashboardToggleButton)
     {
      string toggleBtnText;
      color  toggleBtnBg;
      color  toggleBtnTxt;
      color  toggleBtnBrd;
      string toggleBtnTooltip;

      if(g_dashboardsUserHidden)
        {
         toggleBtnText    = "SHOW DASHBOARD";
         toggleBtnBg      = C'18,105,175'; // Vibrant Marine Blue
         toggleBtnTxt     = clrWhite;
         toggleBtnBrd     = clrAqua;
         toggleBtnTooltip = "Dashboards are currently HIDDEN. Click to SHOW Left & Right Dashboards.";
        }
      else
        {
         toggleBtnText    = "HIDE DASHBOARD";
         toggleBtnBg      = C'35,50,75';   // Slate Dark Navy
         toggleBtnTxt     = clrWhite;
         toggleBtnBrd     = C'85,125,175'; // Slate Blue border
         toggleBtnTooltip = "Dashboards are currently VISIBLE. Click to HIDE Left & Right Dashboards.";
        }

      CreateTopCenterButton(BTN_TOP_DASHBOARD_TOGGLE, toggleBtnText, toggleX, toggleY, toggleWidth, toggleHeight, toggleBtnBg, toggleBtnTxt, toggleBtnBrd, toggleBtnTooltip);
     }
   else
     {
      ObjectDelete(0, BTN_TOP_DASHBOARD_TOGGLE);
     }

// --- BUTTON 3: SHOW/HIDE SSL & MOM ICONS BUTTON ---
   RenderSslMomToggleButton(sslMomX, sslMomY, sslMomWidth, sslMomHeight);

// Clean up obsolete second button from chart if it exists
   ObjectDelete(0, BTN_TOP_PAUSE_DAY);


   if(ShowTopCenterRequiredGap)
     {
      int gapMidX = gapX + (gapWidth / 2);
      string buyGapStr    = "";
      string sellGapStr   = "";
      color  buyGapColor  = C'180,240,180';
      color  sellGapColor = C'180,240,180';
      string gapTooltip   = "";

      if(g_dailyEquityTradingBlocked)
        {
         // Skip heavy dynamic gap / iCustom calculations while daily trading is paused
         buyGapStr    = "TRADING PAUSED (DAILY TARGET HIT)";
         sellGapStr   = StringFormat("WAITING FOR NEXT SESSION (DUBAI %s)", GetNextSessionWaitHourStr());
         buyGapColor  = clrGold;
         sellGapColor = C'175,220,255';
         gapTooltip   = StringFormat("Daily Equity Stop Hit - Trading Paused Until Next Session Dubai %s", GetNextSessionWaitHourStr());
        }
      else
        {
         // Live Dynamic Gap Calculation (Dry-run without log spam)
         double rawBuy = 0.0, rawSell = 0.0;
         string reasonBuy = "", reasonSell = "";
         double finalBuy  = GetDynamicOrderGapDetails(OP_BUY, rawBuy, reasonBuy, false);
         double finalSell = GetDynamicOrderGapDetails(OP_SELL, rawSell, reasonSell, false);

         buyGapStr   = StringFormat("REQUIRED GAP BUY : $%.0f (%s)", finalBuy, reasonBuy);
         buyGapColor = (finalBuy >= 500.0) ? clrGold : C'180,240,180';

         sellGapStr   = StringFormat("REQUIRED GAP SELL: $%.0f (%s)", finalSell, reasonSell);
         sellGapColor = (finalSell >= 500.0) ? clrGold : C'180,240,180';

         gapTooltip = StringFormat("REQUIRED SAME ORDER GAP:\n" +
                                   "BUY : Req $%.2f (%s)\n" +
                                   "SELL: Req $%.2f (%s)",
                                   finalBuy, reasonBuy,
                                   finalSell, reasonSell);
        }

      // Remove any legacy labels that were inside the Dubai panel (once only)
      if(!g_topDubaiLegacyCleaned)
        {
         ObjectDelete(0, TOP_CENTER_DUBAI_PREFIX + "GAP_BUY");
         ObjectDelete(0, TOP_CENTER_DUBAI_PREFIX + "GAP_SELL");
         g_topDubaiLegacyCleaned = true;
        }

      CreateTopCenterDubaiLabel(TOP_CENTER_GAP_PREFIX + "GAP_BUY",  buyGapStr,  gapMidX, gapY + 4,  8, buyGapColor,  "Consolas");
      CreateTopCenterDubaiLabel(TOP_CENTER_GAP_PREFIX + "GAP_SELL", sellGapStr, gapMidX, gapY + 18, 8, sellGapColor, "Consolas");
      if(gapTooltip != g_lastTopGapTooltip)
        {
         ObjectSetString(0, TOP_CENTER_GAP_PREFIX + "PANEL", OBJPROP_TOOLTIP, gapTooltip);
         ObjectSetString(0, TOP_CENTER_GAP_PREFIX + "GAP_BUY", OBJPROP_TOOLTIP, gapTooltip);
         ObjectSetString(0, TOP_CENTER_GAP_PREFIX + "GAP_SELL", OBJPROP_TOOLTIP, gapTooltip);
         g_lastTopGapTooltip = gapTooltip;
        }
     }
   else
     {
      DeleteTopCenterGapObjects();
     }

// Warning message display is handled dynamically by UpdateNoManualWarningDisplay()
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
struct LeftDashOrderSnapshot
  {
   int               ticket;
   int               type;
   double            lots;
   double            openPrice;
   double            sl;
   double            pl;
   datetime          openTime;
   string            comment;
  };

//+------------------------------------------------------------------+
//| FormatDayEquityRetraceFloorBadge                                 |
//| Returns formatted live Daily Equity Retrace/Safety Floor string. |
//+------------------------------------------------------------------+
string FormatDashUSD(double val)
  {
   if(MathAbs(val - MathRound(val)) >= 0.005)
      return DoubleToString(val, 2);
   return DoubleToString(val, 0);
  }

string FormatDayEquityRetraceFloorNextTier(double peakProfit)
  {
   int mult = (balancelomultipler > 0) ? balancelomultipler : 1;
   if(peakProfit >= (200.0 / 5.0) * mult)   // >= $40 * mult
      return "MAX 80%";
   if(peakProfit >= (150.0 / 5.0) * mult)   // >= $30 * mult
      return StringFormat("Nxt:80%%@$%s", FormatDashUSD(40.0 * mult));
   if(peakProfit >= (100.0 / 5.0) * mult)   // >= $20 * mult
      return StringFormat("Nxt:70%%@$%s", FormatDashUSD(30.0 * mult));
   return StringFormat("Nxt:60%%@$%s", FormatDashUSD(20.0 * mult));
  }

string FormatDayEquityRetraceFloorBadge(double openBase, double peakProfit, double floorPct)
  {
   if(g_dailyEquityIsResumedLeg && InpResumeDayTradingTargetMode == RESUME_MODE_TRAIL_STEP)
     {
      if(!g_dailyEquityResumedStepHit)
         return StringFormat("SafetyFlr:$%.2f | Retrace:50-80%%", g_dailyEquityResumeSafetyFloor);

      double legPk  = (g_dailyEquityPeakEquity > g_dailyEquityResumeEquity) ? (g_dailyEquityPeakEquity - g_dailyEquityResumeEquity) : 0.0;
      double legPct = GetDailyEquityRetraceFloorPct(legPk);
      double legFlr = MathMax(g_dailyEquityResumeEquity, g_dailyEquityResumeEquity + (legPk * (legPct / 100.0)));
      return StringFormat("Flr:$%.2f (%.0f%% UP | Pk+$%s | %s)",
                          legFlr, legPct, FormatDashUSD(legPk), FormatDayEquityRetraceFloorNextTier(legPk));
     }
   double floorEq = openBase + (peakProfit * (floorPct / 100.0));
   return StringFormat("Flr:$%.2f (%.0f%% UP | Pk+$%s | %s)",
                       floorEq, floorPct, FormatDashUSD(peakProfit), FormatDayEquityRetraceFloorNextTier(peakProfit));
  }

//+------------------------------------------------------------------+
//| BuildDayEquityTargetBarData                                      |
//| Shared Daily Equity Target & Retrace Floor formatter for both    |
//| standalone (hidden dashboard) and expanded dashboard views.      |
//+------------------------------------------------------------------+
void BuildDayEquityTargetBarData(bool includeSpecialOverrides,
                                 string &outLeftTxt, color &outLeftClr,
                                 string &outRightTxt, color &outRightClr,
                                 string &outCloseInfoTxt, string &outFloorInfoTxt,
                                 color &outBarClr)
  {
   outLeftTxt   = "";
   outLeftClr   = clrSilver;
   outRightTxt  = "";
   outRightClr  = clrSilver;
   outCloseInfoTxt = "";
   outFloorInfoTxt = "";
   outBarClr    = C'18,22,34';

   double deqOpenBase   = (g_dayOpeningBalance > 0.0) ? g_dayOpeningBalance : AccountBalance();
   double deqMult       = (balancelomultipler > 0) ? balancelomultipler : 1;
   double deqBasketMult = GetDailyEquityBasketTypeMultiplier();
   double deqAmountMult = deqMult * deqBasketMult;
   int    deqHoursDecay = 0;
   double deqDecayUSD   = 0.0;
   double deqTarget     = GetEffectiveDailyTargetEquity(deqHoursDecay, deqDecayUSD);
   double deqCurrent    = AccountEquity();
   double deqProfit     = deqCurrent - deqOpenBase;
   double deqRemaining  = MathMax(0.0, deqTarget - deqCurrent);
   double deqTgtProfit  = deqTarget - deqOpenBase;
   double deqPct        = (deqTgtProfit > 0.0) ? (deqProfit / deqTgtProfit * 100.0) : 0.0;
   string deqSign       = (deqProfit >= 0.0) ? "+" : "";
   string deqStatusTxt  = "";
   double deqPeakProfit = (g_dailyEquityPeakEquity > deqOpenBase) ? (g_dailyEquityPeakEquity - deqOpenBase) : MathMax(0.0, deqTarget - deqOpenBase);
   double deqFloorPct   = GetDailyEquityRetraceFloorPct(deqPeakProfit);
   datetime dubaiNow    = TimeCurrent() + (ServerToDubaiOffsetHours * 3600);

   string flrBadge = FormatDayEquityRetraceFloorBadge(deqOpenBase, deqPeakProfit, deqFloorPct);

   if(g_dailyEquityTradingBlocked)
     {
      deqStatusTxt = "PAUSED";
      outBarClr    = C'50,15,15';
      outLeftClr   = clrWhite;
      if(g_dailyEquityAdverseLossHitToday)
         outRightTxt = StringFormat("P/L:%s$%.2f  PAUSED -$%.0f LOSS (TILL %s)", deqSign, deqProfit, DailyEquityMaxLossUSD * deqMult, GetNextSessionWaitHourStr(dubaiNow));
      else
         outRightTxt = StringFormat("P/L:%s$%.2f  PAUSED %s (TILL %s)", deqSign, deqProfit, flrBadge, GetNextSessionWaitHourStr(dubaiNow));
      outRightClr  = clrTomato;

      double pauseBaseUSD = (g_dailyEquityIsResumedLeg && g_dailyEquityResumeEquity > 0.0) ? g_dailyEquityResumeEquity : deqOpenBase;
      double pauseTgtUSD  = (g_dailyEquityTargetHitToday && g_dailyEquityNextStepTarget > 0.0) ? g_dailyEquityNextStepTarget : deqTarget;
      string pauseMultTag = (deqAmountMult > 1) ? StringFormat(" [x%.0f]", deqAmountMult) : "";
      outLeftTxt  = StringFormat("DAY: [%s] B:$%s  T:$%s (+$%s%s)",
                                 deqStatusTxt, FormatDashUSD(pauseBaseUSD), FormatDashUSD(pauseTgtUSD), FormatDashUSD(MathMax(0.0, pauseTgtUSD - pauseBaseUSD)), pauseMultTag);
     }
   else if(g_dayProfitPausedBySpike)
     {
      deqStatusTxt = "SPIKE PAUSE";
      outBarClr    = C'45,28,10';
      outLeftClr   = clrGold;
      double spkDelta = (g_dayProfitSpikePauseStartEquity > 0.0) ? (deqCurrent - g_dayProfitSpikePauseStartEquity) : 0.0;
      string spkSign  = (spkDelta >= 0.0) ? "+" : "";
      double spkBase  = (g_dailyEquityIsResumedLeg && g_dailyEquityResumeEquity > 0.0) ? g_dailyEquityResumeEquity : deqOpenBase;
      double spkTgt   = (g_dailyEquityTargetHitToday && g_dailyEquityNextStepTarget > 0.0) ? g_dailyEquityNextStepTarget : deqTarget;
      outLeftTxt   = StringFormat("DAY: [%s] B:$%.0f  T:$%.0f", deqStatusTxt, spkBase, spkTgt);
      outRightTxt  = StringFormat("DayProfit PAUSED (Collecting Spike) | Spk:%s$%.2f", spkSign, spkDelta);
      outRightClr  = clrOrange;
     }
   else if(includeSpecialOverrides && g_deepDrawdownLiveSlClamped)
     {
      deqStatusTxt = "DD-CLAMP";
      outBarClr    = C'20,45,20';
      outLeftClr   = clrLime;
      outRightTxt  = StringFormat("P/L:%s$%.2f  DD CLAMPED | %s", deqSign, deqProfit, flrBadge);
      outRightClr  = clrLime;
      outLeftTxt   = StringFormat("DAY: [%s] B:$%.0f  T:$%.0f", deqStatusTxt, deqOpenBase, deqTarget);
     }
   else if(includeSpecialOverrides && g_deepDrawdownCooldownUntil > 0 && TimeCurrent() < g_deepDrawdownCooldownUntil)
     {
      int remainMin = (int)((g_deepDrawdownCooldownUntil - TimeCurrent()) / 60) + 1;
      deqStatusTxt = "DD-PAUSE";
      outBarClr    = C'40,30,10';
      outLeftClr   = clrYellow;
      outRightTxt  = StringFormat("P/L:%s$%.2f  DD COOLDOWN (%dm) | %s", deqSign, deqProfit, remainMin, flrBadge);
      outRightClr  = clrGold;
      outLeftTxt   = StringFormat("DAY: [%s] B:$%.0f  T:$%.0f", deqStatusTxt, deqOpenBase, deqTarget);
     }
   else if(includeSpecialOverrides && g_deepDrawdownCycleArmed)
     {
      double baseThreshold = (g_deepDrawdownCycleStartBalance > 0.0) ? g_deepDrawdownCycleStartBalance : deqOpenBase;
      double recTarget = (g_deepDrawdownArmedTarget > 0.0) ? g_deepDrawdownArmedTarget : (baseThreshold - (InpDeepDrawdownRecoveryBufferUSD * deqMult));
      double curEmaAng = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
      double effTarget = recTarget;
      string angTag = "";
      if(InpDeepDrawdownSteepAngleDeg > 0.0 && MathAbs(curEmaAng) > InpDeepDrawdownSteepAngleDeg)
        {
         double armedTgt = (g_deepDrawdownArmedTarget > 0.0) ? g_deepDrawdownArmedTarget : recTarget;
         effTarget = armedTgt * (InpDeepDrawdownSteepAngleTargetPct / 100.0);
         angTag = StringFormat(" [90%%Ang:%.1f°]", curEmaAng);
        }
      deqStatusTxt = "DD-ARMED";
      outBarClr    = C'45,25,10';
      outLeftClr   = clrGold;
      string sepBadge = g_eqSepArmed ? StringFormat(" | SEP50:$%.0f->$%.0f", g_eqSepPeakEquity, g_eqSepProtectFloorEquity) : "";
      outRightTxt  = StringFormat("P/L:%s$%.2f  DD ARMED (TGT:$%.0f%s%s) | %s", deqSign, deqProfit, effTarget, angTag, sepBadge, flrBadge);
      outRightClr  = clrGold;
      outLeftTxt   = StringFormat("DAY: [%s] B:$%.0f  T:$%.0f", deqStatusTxt, baseThreshold, effTarget);
     }
   else if(includeSpecialOverrides && g_eqSepArmed)
     {
      deqStatusTxt = "SEP-50%";
      outBarClr    = C'15,45,50';
      outLeftClr   = clrCyan;
      outRightTxt  = StringFormat("P/L:%s$%.2f  SEP:$%.0f Pk:$%.0f -> 50%%:$%.1f | %s",
                                  deqSign, deqProfit, g_eqSepPointEquity, g_eqSepPeakEquity, g_eqSepProtectFloorEquity, flrBadge);
      outRightClr  = clrCyan;
      outLeftTxt   = StringFormat("DAY: [%s] Sep:$%.0f  Flr:$%.0f", deqStatusTxt, g_eqSepPointEquity, g_eqSepProtectFloorEquity);
     }
   else if(g_dailyEquityIsResumedLeg && InpResumeDayTradingTargetMode == RESUME_MODE_TRAIL_STEP)
     {
      double resStepUSD = DailyEquityTrailStepUSD * deqAmountMult;
      double resProfit  = deqCurrent - g_dailyEquityResumeEquity;
      string resSign    = (resProfit >= 0.0) ? "+" : "";
      deqStatusTxt = (g_dailyEquityStepCount > 0) ? StringFormat("+Step#%d", g_dailyEquityStepCount) : StringFormat("TRAIL+$%.0f", resStepUSD);

      if(!g_dailyEquityResumedStepHit)
        {
         outRightTxt = StringFormat("P/L:%s$%.2f  Step:$%.0f  %s", resSign, resProfit, g_dailyEquityNextStepTarget, flrBadge);
        }
      else
        {
         double legPeakProfit = (g_dailyEquityPeakEquity > g_dailyEquityResumeEquity) ? (g_dailyEquityPeakEquity - g_dailyEquityResumeEquity) : 0.0;
         outRightTxt = StringFormat("P/L:%s$%.2f (Pk:$%.2f)  %s", resSign, resProfit, legPeakProfit, flrBadge);
        }

      if(resProfit > 0.0)
        {
         outBarClr   = C'20,40,12';
         outLeftClr  = clrGold;
         outRightClr = clrGold;
        }
      else if(resProfit < -0.01)
        {
         outBarClr   = C'34,16,18';
         outLeftClr  = clrWhite;
         outRightClr = clrTomato;
        }
      else
        {
         outBarClr   = C'18,22,34';
         outLeftClr  = clrWhite;
         outRightClr = clrWhite;
        }

      string resMultTag = (deqAmountMult > 1) ? StringFormat(" [x%.0f]", deqAmountMult) : "";
      double nextStepTarget = (g_dailyEquityNextStepTarget > 0.0) ? g_dailyEquityNextStepTarget : (g_dailyEquityResumeEquity + resStepUSD);
      outLeftTxt  = StringFormat("DAY: [%s] B:$%s  T:$%s (+$%s%s)",
                                 deqStatusTxt, FormatDashUSD(g_dailyEquityResumeEquity), FormatDashUSD(nextStepTarget), FormatDashUSD(MathMax(0.0, nextStepTarget - g_dailyEquityResumeEquity)), resMultTag);
     }
   else if(g_dailyEquityTargetHitToday)
     {
      double trailStepUSD = DailyEquityTrailStepUSD * deqAmountMult;
      deqStatusTxt = (g_dailyEquityStepCount > 0) ? StringFormat("+$%.0fx%d", trailStepUSD, g_dailyEquityStepCount) : StringFormat("TRAIL+$%.0f", trailStepUSD);
      outBarClr    = C'20,40,12';
      outLeftClr   = clrGold;
      outRightTxt  = StringFormat("P/L:%s$%.2f (Pk:$%.2f)  %s", deqSign, deqProfit, deqPeakProfit, flrBadge);
      outRightClr  = clrGold;
      double nextStepTarget = (g_dailyEquityNextStepTarget > 0.0) ? g_dailyEquityNextStepTarget : deqTarget;
      outLeftTxt  = StringFormat("DAY: [%s] B:$%s  T:$%s",
                                 deqStatusTxt, FormatDashUSD(deqOpenBase), FormatDashUSD(nextStepTarget));
     }
   else if(deqPct >= 90.0)
     {
      deqStatusTxt = "NEAR";
      outBarClr    = C'50,40,10';
      outLeftClr   = clrGold;
      outRightTxt  = StringFormat("P/L:%s$%.2f (%.0f%%)  Rem:$%.2f | %s", deqSign, deqProfit, MathMax(0.0, MathMin(deqPct, 100.0)), deqRemaining, flrBadge);
      outRightClr  = clrGold;
     }
   else if(deqProfit > 0.0)
     {
      deqStatusTxt = "ACTIVE";
      outBarClr    = C'12,32,20';
      outLeftClr   = clrLime;
      outRightTxt  = StringFormat("P/L:%s$%.2f (%.0f%%)  Rem:$%.2f | %s", deqSign, deqProfit, MathMax(0.0, MathMin(deqPct, 100.0)), deqRemaining, flrBadge);
      outRightClr  = clrLime;
     }
   else if(deqProfit < -0.01)
     {
      deqStatusTxt = "WAIT";
      outBarClr    = C'34,16,18';
      outLeftClr   = clrWhite;
      outRightTxt  = StringFormat("P/L:%s$%.2f (0%%)  Rem:$%.2f | %s", deqSign, deqProfit, deqRemaining, flrBadge);
      outRightClr  = clrTomato;
     }
   else
     {
      deqStatusTxt = "WAIT";
      outBarClr    = C'18,22,34';
      outLeftClr   = clrWhite;
      outRightTxt  = StringFormat("P/L:%s$%.2f (0%%)  Rem:$%.2f | %s", deqSign, deqProfit, deqRemaining, flrBadge);
      outRightClr  = clrWhite;
     }

   if(outLeftTxt == "")
     {
      string multTag  = (deqAmountMult > 1) ? StringFormat(" [x%.0f]", deqAmountMult) : "";
      string decayTag = (deqHoursDecay > 0) ? StringFormat(" (%dH-Decay)", deqHoursDecay) : "";
      outLeftTxt = StringFormat("DAY: [%s] B:$%s  T:$%s (+$%s%s%s)",
                                deqStatusTxt, FormatDashUSD(deqOpenBase), FormatDashUSD(deqTarget), FormatDashUSD(deqTgtProfit), multTag, decayTag);
     }
   double safetyBufferBaseUSD = (DailyEquitySafetyFloor > 0.0) ? DailyEquitySafetyFloor : DailyEquityTrailStepUSD;
   double safetyBufferMult = (DailyEquitySafetyFloor > 0.0) ? deqMult : deqAmountMult;
   double safetyBufferUSD = safetyBufferBaseUSD * safetyBufferMult;
   outCloseInfoTxt = "MAX LOSS: DISABLED";
   if(DailyEquityMaxLossUSD > 0.0)
      {
       double maxLossUSD = DailyEquityMaxLossUSD * deqMult;
       if(g_dayOpeningBalance > 0.0)
          outCloseInfoTxt = StringFormat("MAX LOSS: $%.0f x %.0f = $%.0f | Close <= $%.2f",
                                         DailyEquityMaxLossUSD, deqMult, maxLossUSD, g_dayOpeningBalance - maxLossUSD);
       else
          outCloseInfoTxt = StringFormat("MAX LOSS: $%.0f x %.0f = $%.0f | Waiting base",
                                         DailyEquityMaxLossUSD, deqMult, maxLossUSD);
      }
   outFloorInfoTxt = StringFormat("SAFETY: $%.0f x %.0f = $%.0f | %s",
                                  safetyBufferBaseUSD, safetyBufferMult, safetyBufferUSD, flrBadge);
   outRightTxt = StringFormat("DT-%s DTS-%d",
                              g_dailyEquityTargetHitToday ? "Yes" : "NO",
                              g_dailyEquityStepCount);
  }

//+------------------------------------------------------------------+
//| RenderDayEquityTargetBar                                         |
//| Dynamically sizes DEQTGT_BAR and positions DEQTGT_R so labels    |
//| never overlap and Retrace Floor text is never clipped.           |
//+------------------------------------------------------------------+
void RenderDayEquityTargetBar(int x, int curY, int width, int deqFontSize, int deqBarHeight,
                              string leftTxt, color leftClr, string rightTxt, color rightClr, color barClr)
  {
   int tx       = x + 12;
   int deqTextY = curY + ((deqBarHeight - deqFontSize) / 2) - 1;
   int charPx   = (deqFontSize >= 14) ? 10 : ((deqFontSize >= 12) ? 8 : 7);
   int leftPx   = (StringLen(leftTxt) * charPx) + 20;
   int rightPx  = (StringLen(rightTxt) * charPx) + 16;
   int deqRightX = MathMax(tx + leftPx, x + width - rightPx);
   int barWidth  = MathMax(width, (deqRightX - x) + rightPx);

   CreateLeftLivePanel(LEFT_LIVE_PREFIX+"DEQTGT_BAR", x, curY, barWidth, deqBarHeight, barClr);
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DEQTGT_L",   leftTxt,  tx,        deqTextY, deqFontSize, leftClr,  InpLeftDashDayEqTargetFont);
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DEQTGT_R",   rightTxt, deqRightX, deqTextY, deqFontSize, rightClr, InpLeftDashDayEqTargetFont);
  }

//+------------------------------------------------------------------+
//| RenderDayEquityProtectionInfo                                    |
//+------------------------------------------------------------------+
void RenderDayEquityProtectionInfo(int x, int curY, int width, int fontSize,
                                   string closeInfoTxt, string floorInfoTxt)
  {
   int infoFontSize = (fontSize >= 14) ? 10 : fontSize;
   int charPx = (infoFontSize >= 10) ? 7 : 6;
   int barWidth = MathMax(width, MathMax((StringLen(closeInfoTxt) * charPx) + 24, (StringLen(floorInfoTxt) * charPx) + 24));

   CreateLeftLivePanel(LEFT_LIVE_PREFIX+"DEQINFO_CLOSE_BAR", x, curY, barWidth, 22, C'34,22,18');
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DEQINFO_CLOSE_TXT", closeInfoTxt, x+12, curY+4, infoFontSize, clrWhite);
   CreateLeftLivePanel(LEFT_LIVE_PREFIX+"DEQINFO_FLOOR_BAR", x, curY+22, barWidth, 22, C'18,28,38');
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DEQINFO_FLOOR_TXT", floorInfoTxt, x+12, curY+26, infoFontSize, clrGold);
  }

//+------------------------------------------------------------------+
//| UpdateDayEquityTargetBarStandalone                               |
//| USER RULE: Exclude Day Equity target base info from Hide Dash    |
//| Draws / refreshes day target and protection rows when hidden     |
//+------------------------------------------------------------------+
void UpdateDayEquityTargetBarStandalone()
  {
   if(!InpShowLeftDashDayEqTargetRow)
     {
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQTGT_BAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQTGT_L");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQTGT_R");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_CLOSE_BAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_CLOSE_TXT");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_FLOOR_BAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_FLOOR_TXT");
      return;
     }

   string deqLeftTxt = "", deqRightTxt = "", deqCloseInfoTxt = "", deqFloorInfoTxt = "";
   color  deqTxtClr = clrSilver, deqRightClr = clrSilver, deqBarClr = C'18,22,34';
   BuildDayEquityTargetBarData(false, deqLeftTxt, deqTxtClr, deqRightTxt, deqRightClr,
                               deqCloseInfoTxt, deqFloorInfoTxt, deqBarClr);

   int deqFontSize  = (InpLeftDashDayEqTargetFontSize > 0) ? InpLeftDashDayEqTargetFontSize : 16;
   int deqBarHeight = (InpShowLeftDashDayEqTargetRow && deqFontSize >= 14) ? 36 : 22;
   int minDashWidth = (InpShowLeftDashDayEqTargetRow && deqFontSize >= 14) ? 740 : 560;
   int x     = LeftDashboardX;
   int curY  = LeftDashboardY + 38;
   int width = MathMax(LeftDashboardWidth + 230, minDashWidth);

   RenderDayEquityTargetBar(x, curY, width, deqFontSize, deqBarHeight,
                            deqLeftTxt, deqTxtClr, deqRightTxt, deqRightClr, deqBarClr);
   RenderDayEquityProtectionInfo(x, curY + deqBarHeight, width, deqFontSize,
                                 deqCloseInfoTxt, deqFloorInfoTxt);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void UpdateLeftLiveOrdersDashboard(bool force = false)
  {
   if(!ShowLeftLiveOrdersDashboard)
      return;

   if(g_dashboardsUserHidden && !force)
      return;

   bool isVisTester   = (IsTesting() && IsVisualMode());
   bool isInstantDemo = (!IsTesting() && IsDemo() && InpDemoInstantDashboard);
   datetime nowSec = TimeCurrent();
   uint nowMs = GetTickCount();
   if(!force && !isInstantDemo)
     {
      if(isVisTester)
        {
         if(!InpTesterInstantDashboard && InpTesterDashboardIntervalSec > 0 &&
            g_lastLeftDashUpdateSec > 0 && nowSec >= g_lastLeftDashUpdateSec &&
            (nowSec - g_lastLeftDashUpdateSec) < InpTesterDashboardIntervalSec)
            return;
        }
      else
        {
         uint minInterval = (uint)MathMax(500, DashboardUpdateIntervalMs);
         if(g_lastLeftDashUpdateMs != 0 && (uint)(nowMs - g_lastLeftDashUpdateMs) < minInterval)
            return;
        }
     }
   g_lastLeftDashUpdateMs  = nowMs;
   g_lastLeftDashUpdateSec = nowSec;

   if(g_dashboardsUserHidden)
     {
      UpdateDayEquityTargetBarStandalone();
      return;
     }

   if(!g_leftDashNightBarV3Reset || !g_leftDashStreamlinedV1Reset)
     {
      DeleteLeftLiveOrdersDashboardObjects();
      g_leftDashNightBarV3Reset    = true;
      g_leftDashStreamlinedV1Reset = true;
     }

   int total=0,buyCount=0,sellCount=0,pendingCount=0;
   int splittableBuyCount=0,splittableSellCount=0;
   double buyLots=0,sellLots=0,buyPL=0,sellPL=0,netPL=0;
   double symMinLot  = MarketInfo(Symbol(), MODE_MINLOT);
   double symLotStep = MarketInfo(Symbol(), MODE_LOTSTEP);
   if(symMinLot <= 0.0)
      symMinLot = 0.01;
   if(symLotStep <= 0.0)
      symLotStep = 0.01;
   int symLotDigits = (symLotStep >= 1.0) ? 0 : ((symLotStep >= 0.1) ? 1 : ((symLotStep >= 0.01) ? 2 : 3));
   int rows=LeftDashboardMaxRows;
   if(rows<1)
      rows=1;
   if(rows>24)
      rows=24;
   LeftDashOrderSnapshot dashOrders[64];
   int dashOrderCount = 0;

   for(int i=OrdersTotal()-1; i>=0; i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES))
         continue;
      if(OrderSymbol()!=Symbol() || OrderMagicNumber()!=MagicNumber)
         continue;
      int type=OrderType();
      if(type!=OP_BUY && type!=OP_SELL && type!=OP_BUYSTOP && type!=OP_SELLSTOP && type!=OP_BUYLIMIT && type!=OP_SELLLIMIT)
         continue;
      total++;
      double orderLots = OrderLots();
      double orderPL = (type==OP_BUY || type==OP_SELL) ? (OrderProfit()+OrderSwap()+OrderCommission()) : 0.0;
      if(type==OP_BUY)
        {
         buyCount++;
         buyLots+=orderLots;
         buyPL+=orderPL;
         if(NormalizeDouble(orderLots - symMinLot, symLotDigits) >= (symLotStep - 1e-8))
            splittableBuyCount++;
        }
      else
         if(type==OP_SELL)
           {
            sellCount++;
            sellLots+=orderLots;
            sellPL+=orderPL;
            if(NormalizeDouble(orderLots - symMinLot, symLotDigits) >= (symLotStep - 1e-8))
               splittableSellCount++;
           }
         else
            pendingCount++;
      if(type==OP_BUY || type==OP_SELL)
         netPL+=orderPL;

      if(dashOrderCount < 64)
        {
         dashOrders[dashOrderCount].ticket    = OrderTicket();
         dashOrders[dashOrderCount].type      = type;
         dashOrders[dashOrderCount].lots      = orderLots;
         dashOrders[dashOrderCount].openPrice = OrderOpenPrice();
         dashOrders[dashOrderCount].sl        = OrderStopLoss();
         dashOrders[dashOrderCount].pl        = orderPL;
         dashOrders[dashOrderCount].openTime  = OrderOpenTime();
         dashOrders[dashOrderCount].comment   = OrderComment();
         dashOrderCount++;
        }
     }
   int deqFontSize  = (InpLeftDashDayEqTargetFontSize > 0) ? InpLeftDashDayEqTargetFontSize : 16;
   int deqBarHeight = (InpShowLeftDashDayEqTargetRow && deqFontSize >= 14) ? 36 : 22;
   int deqBarExtraY = InpShowLeftDashDayEqTargetRow ? (deqBarHeight - 22) : 0;
   int minDashWidth = (InpShowLeftDashDayEqTargetRow && deqFontSize >= 14) ? 740 : 560;
   int x=LeftDashboardX, y=LeftDashboardY, tx=x+12, width=MathMax(LeftDashboardWidth+230, minDashWidth);

   int intermediateBarsCount = 0;
   if(InpShowLeftDashHourlyEngineRows)
      intermediateBarsCount += 3;
   if(InpShowLeftDashDayEqTargetRow)
      intermediateBarsCount += 3;
   if(InpShowLeftDashNightCloseRow)
      intermediateBarsCount += 1;
   if(InpShowLeftDashPriceGapRow)
      intermediateBarsCount += 1;
   if(InpShowLeftDashStepLossRow)
      intermediateBarsCount += 1;

   int curY            = y + 38;
   int summaryBarY     = curY + (intermediateBarsCount * 22) + deqBarExtraY;
   int tableHeaderY    = summaryBarY + 42 + 8;
   int orderRowsStartY = tableHeaderY + 20;
   int panelHeight     = (orderRowsStartY - y) + (rows * 20) + 24;
   color pnlColor=clrWhite;
   if(netPL>0)
      pnlColor=clrLime;
   else
      if(netPL<0)
         pnlColor=clrTomato;

   string netPLStr  = (netPL>=0  ? "+" : "") + DoubleToString(netPL,2);
   string buyPLStr  = (buyPL>=0  ? "+" : "") + DoubleToString(buyPL,2);
   string sellPLStr = (sellPL>=0 ? "+" : "") + DoubleToString(sellPL,2);

   int leftHeaderWidth = 415;
   int panelTopY       = y + 38;
   int panelRemainH    = MathMax(20, panelHeight - 38);

   CreateLeftLivePanel(LEFT_LIVE_PREFIX+"PANEL", x, panelTopY, width, panelRemainH, C'12,16,22');
   CreateLeftLivePanel(LEFT_LIVE_PREFIX+"HEADER", x, y, leftHeaderWidth, 38, C'25,70,115');
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"TITLE", "LIVE POSITION MONITOR", tx, y+8, 11, clrWhite);

   double liveBal = AccountBalance();
   double liveEq  = AccountEquity();
   double eqDiffUSD = liveEq - liveBal;
   double liveBuyDdUSD  = (buyPL  < 0.0) ? (-buyPL)  : 0.0;
   double liveSellDdUSD = (sellPL < 0.0) ? (-sellPL) : 0.0;
   double liveBuyDdPct  = (liveBal > 0.0 && liveBuyDdUSD  > 0.0) ? ((liveBuyDdUSD  / liveBal) * 100.0) : 0.0;
   double liveSellDdPct = (liveBal > 0.0 && liveSellDdUSD > 0.0) ? ((liveSellDdUSD / liveBal) * 100.0) : 0.0;
   double tmpCutB = 0.0, tmpCutS = 0.0;
   int    buyTier  = InpEnableEqDdLotReduction ? ResolveEqDdTierAndCut(liveBuyDdPct,  tmpCutB) : 0;
   int    sellTier = InpEnableEqDdLotReduction ? ResolveEqDdTierAndCut(liveSellDdPct, tmpCutS) : 0;
   int    leftTier = MathMax(buyTier, sellTier);
   bool   buyDom   = (liveBuyDdPct >= liveSellDdPct);
   double maxSideDdPct = buyDom ? liveBuyDdPct : liveSellDdPct;
   double maxSideDdUSD = buyDom ? liveBuyDdUSD : liveSellDdUSD;
   string maxSideName  = buyDom ? "BUY" : "SELL";
   bool   hrlyBreachBuy  = (!InpEnableEqDdLotReduction && InpEnableHourlySideLossCut && InpEnableHourlyPlanBSideLossCut && liveBuyDdPct  > InpHourlySideLossThresholdPct);
   bool   hrlyBreachSell = (!InpEnableEqDdLotReduction && InpEnableHourlySideLossCut && InpEnableHourlyPlanBSideLossCut && liveSellDdPct > InpHourlySideLossThresholdPct);
   bool   hrlyBreachAny  = (hrlyBreachBuy || hrlyBreachSell);
   datetime liveHrlyNow   = TimeCurrent();
   datetime liveHrlyDub   = (liveHrlyNow > 0) ? (liveHrlyNow + (ServerToDubaiOffsetHours * 3600)) : 0;
   int      liveHrlyDay   = (liveHrlyDub > 0) ? GetDubai16TradingDayKey(liveHrlyDub) : -1;
   double   liveHrlyOpenE = (g_dubaiDayOpeningEquity > 0.0 && g_dubaiNightCloseDayKey == liveHrlyDay)
                            ? g_dubaiDayOpeningEquity : liveEq;
   double   liveHrlyEqPct = (liveHrlyOpenE > 0.0) ? (((liveEq - liveHrlyOpenE) / liveHrlyOpenE) * 100.0) : 0.0;
   string   liveHrlySign  = (liveHrlyEqPct >= 0.0) ? "+" : "";
   double   liveHrlyAThr  = (InpHourlyPlanADayProfitPct > 0.0) ? InpHourlyPlanADayProfitPct : 5.0;
   double   liveHrlyCThr  = (InpHourlyPlanCDayProfitPct > 0.0) ? InpHourlyPlanCDayProfitPct : 10.0;
   int      liveHrlyDMin  = 1;
   long     liveHrlyDHour = 0;
   double   liveHrlyDThr  = ResolveHourlyPlanDMinuteAndThreshold(liveHrlyNow, liveHrlyDMin, liveHrlyDHour);
   bool     hrlyDLockedH  = ((InpHourlyPlanDOncePerHour && g_hourlyPlanDDoneHourSlot == liveHrlyDHour) ||
                             (InpHourlyPlanDOncePerDay && g_hourlyPlanDDoneToday));
   double   liveOpenBaseA = 0.0, liveTgtA = 0.0, liveValA = 0.0;
   double   liveReqEqA    = GetHourlyPlanRequiredEquity(liveHrlyAThr, liveOpenBaseA, liveTgtA, liveValA);
   double   liveOpenBaseC = 0.0, liveTgtC = 0.0, liveValC = 0.0;
   double   liveReqEqC    = GetHourlyPlanRequiredEquity(liveHrlyCThr, liveOpenBaseC, liveTgtC, liveValC);
   double   liveOpenBaseD = 0.0, liveTgtD = 0.0, liveValD = 0.0;
   double   liveReqEqD    = GetHourlyPlanRequiredEquity(liveHrlyDThr, liveOpenBaseD, liveTgtD, liveValD);

   bool     hrlyPlanAArmed = (!InpEnableEqDdLotReduction && InpEnableHourlySideLossCut &&
                              InpEnableHourlyPlanADayProfitClose &&
                              (!InpHourlyPlanAOncePerDay || !g_hourlyPlanADoneToday) &&
                              liveOpenBaseA > 0.0 && liveEq > liveReqEqA &&
                              (!InpHourlyPlanARequireHigherHit || g_hourlyPlanAHitsToday == 0 || (liveEq > g_hourlyPlanALastHitEquity && ((liveEq - liveOpenBaseA)/liveOpenBaseA*100.0) > (g_hourlyPlanAHighestHitPct + MathMax(0.0, InpHourlyPlanAHitStepPct)))) &&
                              (buyCount + sellCount) > 0);
   bool     hrlyPlanCArmed = (!InpEnableEqDdLotReduction && InpEnableHourlySideLossCut &&
                              InpEnableHourlyPlanCDayProfitClose &&
                              (!InpHourlyPlanCOncePerDay || !g_hourlyPlanCDoneToday) &&
                              liveOpenBaseC > 0.0 && liveEq > liveReqEqC &&
                              (!InpHourlyPlanCRequireHigherHit || g_hourlyPlanCHitsToday == 0 || (liveEq > g_hourlyPlanCLastHitEquity && ((liveEq - liveOpenBaseC)/liveOpenBaseC*100.0) > (g_hourlyPlanCHighestHitPct + MathMax(0.0, InpHourlyPlanCHitStepPct)))) &&
                              (buyCount + sellCount) > 0);
   bool     hrlyPlanDArmed = (!InpEnableEqDdLotReduction && InpEnableHourlySideLossCut &&
                              InpEnableHourlyPlanDDayProfitClose &&
                              !hrlyDLockedH &&
                              liveOpenBaseD > 0.0 && liveEq > liveReqEqD &&
                              (!InpHourlyPlanDRequireHigherHit || g_hourlyPlanDHitsToday == 0 || (liveEq > g_hourlyPlanDLastHitEquity && ((liveEq - liveOpenBaseD)/liveOpenBaseD*100.0) > (g_hourlyPlanDHighestHitPct + MathMax(0.0, InpHourlyPlanDHitStepPct)))) &&
                              (buyCount + sellCount) > 0);

   double curAcctDdUSD = (liveBal > liveEq) ? (liveBal - liveEq) : 0.0;
   color  eqBadgeClr = clrSilver;
   string eqBadgeTxt = "";
   if(liveBuyDdPct > 0.0 && liveSellDdPct > 0.0)
     {
      string hitTag = "";
      if(leftTier >= 1)
        {
         string domCh = buyDom ? "B" : "S";
         datetime domHitT = buyDom ? g_eqDdBuyLastHitTime : g_eqDdSellLastHitTime;
         int      domHitR = buyDom ? g_eqDdBuyLastHitTier : g_eqDdSellLastHitTier;
         if(domHitT > 0 && domHitR == leftTier)
            hitTag = StringFormat(" [%s:T%d %s]", domCh, leftTier, TimeToString(domHitT + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES));
         else
            hitTag = StringFormat(" [%s:T%d]", domCh, leftTier);
        }
      else
         if(hrlyPlanDArmed)
            hitTag = StringFormat(" [1M-D:m%d +%.1f%%]", liveHrlyDMin, liveHrlyEqPct);
         else
            if(hrlyPlanCArmed)
               hitTag = StringFormat(" [15M-C +%.1f%%]", liveHrlyEqPct);
            else
               if(hrlyPlanAArmed)
                  hitTag = StringFormat(" [1H-A +%.1f%%]", liveHrlyEqPct);
               else
                  if(hrlyBreachAny)
                     hitTag = StringFormat(" [1H-B >%.0f%%L]", InpHourlySideLossThresholdPct);
                  else
                     if(InpEnableEqDdLotReduction && g_eqDdSessionPeakPct > 0.0)
                        hitTag = StringFormat(" | Pk:%.1f%%", g_eqDdSessionPeakPct);
      eqBadgeClr = (leftTier >= 1) ? GetEqDdTierColor(leftTier) : (hrlyPlanDArmed ? clrDeepSkyBlue : (hrlyPlanCArmed ? clrGold : (hrlyPlanAArmed ? clrLime : (hrlyBreachAny ? clrOrangeRed : clrTomato))));
      eqBadgeTxt = StringFormat("DD B:%.1f%% S:%.1f%%%s", liveBuyDdPct, liveSellDdPct, hitTag);
     }
   else
      if(maxSideDdPct > 0.0)
        {
         string absLossStr = (maxSideDdUSD >= 1000.0) ? DoubleToString(maxSideDdUSD, 0) : DoubleToString(maxSideDdUSD, 2);
         string tierTag    = "";
         int    domDoneT   = buyDom ? g_eqDdBuyCycleHighestTier : g_eqDdSellCycleHighestTier;
         double domCutPct  = buyDom ? tmpCutB : tmpCutS;
         if(leftTier >= 1)
            tierTag = StringFormat(" [T%d -%.0f%%L]", leftTier, domCutPct);
         else
            if(InpEnableEqDdLotReduction && domDoneT >= 1)
               tierTag = StringFormat(" [T%d Done]", domDoneT);
            else
               if(hrlyPlanDArmed)
                  tierTag = StringFormat(" [1M-D:m%d +%.1f%%]", liveHrlyDMin, liveHrlyEqPct);
               else
                  if(hrlyPlanCArmed)
                     tierTag = StringFormat(" [15M-C +%.1f%%]", liveHrlyEqPct);
                  else
                     if(hrlyPlanAArmed)
                        tierTag = StringFormat(" [1H-A +%.1f%%]", liveHrlyEqPct);
                     else
                        if(hrlyBreachAny)
                           tierTag = StringFormat(" [1H-B >%.0f%%L]", InpHourlySideLossThresholdPct);
                        else
                           if(InpEnableEqDdLotReduction && g_eqDdSessionPeakPct > 0.0)
                              tierTag = StringFormat(" | Pk:%.1f%%", g_eqDdSessionPeakPct);
         eqBadgeClr = (leftTier >= 1) ? GetEqDdTierColor(leftTier) : (hrlyPlanDArmed ? clrDeepSkyBlue : (hrlyPlanCArmed ? clrGold : (hrlyPlanAArmed ? clrLime : (hrlyBreachAny ? clrOrangeRed : clrTomato))));
         eqBadgeTxt = StringFormat("%s DD: %.1f%% (-$%s)%s", maxSideName, maxSideDdPct, absLossStr, tierTag);
        }
      else
        {
         string gainStr = (eqDiffUSD >= 1000.0) ? DoubleToString(eqDiffUSD, 0) : DoubleToString(eqDiffUSD, 2);
         string pkTag   = (InpEnableEqDdLotReduction && g_eqDdSessionPeakPct > 0.0)
                          ? StringFormat(" | Pk:%.1f%%", g_eqDdSessionPeakPct)
                          : ((!InpEnableEqDdLotReduction && InpEnableHourlySideLossCut)
                             ? StringFormat(" | D:m%d>%.0f%s %d/%d/%d/%d", liveHrlyDMin, liveHrlyDThr, (hrlyDLockedH ? "L" : "%"),
                                            g_hourlyPlanATotalSweeps, g_hourlySideLossTotalCuts, g_hourlyPlanCTotalSweeps, g_hourlyPlanDTotalSweeps)
                             : "");
         eqBadgeClr = hrlyPlanDArmed ? clrDeepSkyBlue : ((eqDiffUSD > 0.0) ? clrLime : clrSilver);
         eqBadgeTxt = StringFormat("SIDE DD: 0.0%% (+$%s)%s", gainStr, pkTag);
        }
   int eqBadgeWidth = MathMax(160, leftHeaderWidth - 210);
   CreateLeftLivePanel(LEFT_LIVE_PREFIX+"EQDD_BG", x+202, y+6, eqBadgeWidth, 26, C'14,18,26');
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"EQDD_TXT", eqBadgeTxt, x+208, y+11, 9, eqBadgeClr);
   ObjectDelete(0, LEFT_LIVE_PREFIX+"SYMBOL");

// Row 2 (y+38): Live Current DD Status Bar (Per-Side % / Active Tier / Wait / Next Trigger)
   bool leftWaitBuy  = (InpEnableEqDdLotReduction && buyTier  > 0 && g_eqDdBuyLastReachTime  > 0 && buyTier  >= g_eqDdBuyLastReachTier  && g_eqDdBuyLastReachTime  > g_eqDdBuyLastHitTime  && g_eqDdBuyLastReachReason  != "");
   bool leftWaitSell = (InpEnableEqDdLotReduction && sellTier > 0 && g_eqDdSellLastReachTime > 0 && sellTier >= g_eqDdSellLastReachTier && g_eqDdSellLastReachTime > g_eqDdSellLastHitTime && g_eqDdSellLastReachReason != "");
   bool leftPending  = (leftWaitBuy || leftWaitSell);
   bool anySideDone  = (g_eqDdBuyCycleHighestTier >= 1 || g_eqDdSellCycleHighestTier >= 1);

   string ddStatLeftTxt  = "";
   color  ddStatLeftClr  = clrSilver;
   string ddStatRightTxt = "";
   color  ddStatRightClr = clrLightGray;

   if(!InpEnableEqDdLotReduction)
     {
      if(InpEnableHourlySideLossCut)
        {
         string nxt1hClk = (g_hourlySideLossNextRunTime > 0)
                           ? TimeToString(g_hourlySideLossNextRunTime + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES)
                           : "--:--";
         string nxt15mClk = (g_hourlyPlanCNextRunTime > 0)
                            ? TimeToString(g_hourlyPlanCNextRunTime + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES)
                            : "--:--";
         string nxt1mClk = (g_hourlyPlanDNextRunTime > 0)
                           ? TimeToString(g_hourlyPlanDNextRunTime + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES)
                           : "--:--";
         if(hrlyPlanDArmed)
           {
            ddStatLeftTxt = StringFormat("1M PLAN-D  : m%d Eq:$%.0f>Tgt:$%.0f WAIT %s -> CLOSE ALL",
                                         liveHrlyDMin, liveEq, liveReqEqD, nxt1mClk);
            ddStatLeftClr = clrDeepSkyBlue;
           }
         else
            if(hrlyPlanCArmed)
              {
               ddStatLeftTxt = StringFormat("15M PLAN-C : Eq:$%.0f>Tgt:$%.0f WAIT %s -> CLOSE ALL",
                                            liveEq, liveReqEqC, nxt15mClk);
               ddStatLeftClr = clrGold;
              }
            else
               if(hrlyPlanAArmed)
                 {
                  ddStatLeftTxt = StringFormat("1H PLAN-A  : Eq:$%.0f>Tgt:$%.0f WAIT %s -> CLOSE ALL",
                                               liveEq, liveReqEqA, nxt1hClk);
                  ddStatLeftClr = clrLime;
                 }
               else
                  if(hrlyBreachAny)
                    {
                     ddStatLeftTxt = StringFormat("1H PLAN-B  : B:%.1f%% S:%.1f%% (>%.0f%% WAIT %s)",
                                                  liveBuyDdPct, liveSellDdPct, InpHourlySideLossThresholdPct, nxt1hClk);
                     ddStatLeftClr = clrOrangeRed;
                    }
                  else
                    {
                     string dStateTag = !InpEnableHourlyPlanDDayProfitClose ? "Off"
                                        : (hrlyDLockedH ? StringFormat("m%dLOCK", liveHrlyDMin)
                                           : StringFormat("m%d>%.0f%%", liveHrlyDMin, liveHrlyDThr));
                     ddStatLeftTxt = StringFormat("1H %s : Eq:%s%.1f%% (D:%s) | B:%.1f%% S:%.1f%%",
                                                  (InpEnableHourlyPlanBSideLossCut ? "A/B/C/D" : "A/C/D  "),
                                                  liveHrlySign, liveHrlyEqPct, dStateTag,
                                                  liveBuyDdPct, liveSellDdPct);
                     ddStatLeftClr = (maxSideDdPct > 0.0) ? clrWhite : clrLime;
                    }
         ddStatRightTxt = StringFormat("1H:%s 15M:%s | %d/%d/%d/%d", nxt1hClk, nxt15mClk, g_hourlyPlanATotalSweeps, g_hourlySideLossTotalCuts, g_hourlyPlanCTotalSweeps, g_hourlyPlanDTotalSweeps);
         ddStatRightClr = (g_hourlyPlanATotalSweeps > 0 || g_hourlyPlanCTotalSweeps > 0 || g_hourlyPlanDTotalSweeps > 0 || g_hourlySideLossTotalCuts > 0 || hrlyPlanDArmed || hrlyPlanCArmed || hrlyPlanAArmed || hrlyBreachAny) ? clrGold : clrLightGray;
        }
      else
        {
         string rlfStateTag = g_drawdownReliefExecuted ? "SL SET" : (g_drawdownReliefArmed ? "ARMED" : (g_drawdownReliefPeakUSD > 0.0 ? "TRACK" : "IDLE"));
         ddStatLeftTxt  = StringFormat("DD STATUS  : EQ-DD DISABLED (RLF: %s | AcctDD:$%.0f)", rlfStateTag, curAcctDdUSD);
         ddStatLeftClr  = clrSilver;
         ddStatRightTxt = "EQ-DD Off";
         ddStatRightClr = clrSilver;
        }
     }
   else
     {
      bool   pickStatBuy = (MathMax(buyTier, g_eqDdBuyCycleHighestTier) > MathMax(sellTier, g_eqDdSellCycleHighestTier)) ||
                           (MathMax(buyTier, g_eqDdBuyCycleHighestTier) == MathMax(sellTier, g_eqDdSellCycleHighestTier) && liveBuyDdPct >= liveSellDdPct);
      int    statCurT   = pickStatBuy ? buyTier : sellTier;
      int    statDoneT  = pickStatBuy ? g_eqDdBuyCycleHighestTier : g_eqDdSellCycleHighestTier;
      double statCutPct = pickStatBuy ? tmpCutB : tmpCutS;
      string statSideCh = pickStatBuy ? "B" : "S";
      double nextThresh = 0.0;
      int    nextTier   = ResolveNextEqDdTier(statCurT, statDoneT, nextThresh);
      ddStatRightTxt = StringFormat("Next:T%d@%.0f%% | Cut:%d(-%.2fL)", nextTier, nextThresh, g_eqDdTotalPartialCuts, g_eqDdTotalLotsReduced);
      ddStatRightClr = (g_eqDdTotalPartialCuts > 0 || leftTier >= 1) ? clrGold : clrLightGray;

      if(g_eqDdCloseAllPending)
        {
         ddStatLeftTxt = StringFormat("DD STATUS  : CLOSE-ALL | B:%.1f%% S:%.1f%% | Pk:%.1f%%", liveBuyDdPct, liveSellDdPct, g_eqDdSessionPeakPct);
         ddStatLeftClr = clrRed;
        }
      else
         if(leftPending)
           {
            bool   pickWBuy = (leftWaitBuy && (!leftWaitSell || buyTier > sellTier || (buyTier == sellTier && liveBuyDdPct >= liveSellDdPct)));
            string wSCh     = pickWBuy ? "B" : "S";
            int    wT       = pickWBuy ? buyTier : sellTier;
            string wRsn     = pickWBuy ? g_eqDdBuyLastReachReason : g_eqDdSellLastReachReason;
            double wPct     = pickWBuy ? liveBuyDdPct : liveSellDdPct;
            ddStatLeftTxt = StringFormat("DD STATUS  : %s-T%d WAIT (%s) | B:%.1f%% S:%.1f%% | Pk:%.1f%%",
                                         wSCh, wT, wRsn, liveBuyDdPct, liveSellDdPct, g_eqDdSessionPeakPct);
            if(StringLen(ddStatLeftTxt) > 61)
               ddStatLeftTxt = StringFormat("DD STATUS  : %s-T%d WAIT (%s) | %.1f%% | Pk:%.1f%%", wSCh, wT, wRsn, wPct, g_eqDdSessionPeakPct);
            ddStatLeftClr = GetEqDdTierColor(wT);
           }
         else
            if(leftTier >= 1)
              {
               ddStatLeftTxt = StringFormat("DD STATUS  : %s-T%d ACTIVE (-%.0f%%L) | B:%.1f%% S:%.1f%% | Pk:%.1f%%",
                                            statSideCh, leftTier, statCutPct, liveBuyDdPct, liveSellDdPct, g_eqDdSessionPeakPct);
               ddStatLeftClr = GetEqDdTierColor(leftTier);
              }
            else
               if(anySideDone)
                 {
                  ddStatLeftTxt = StringFormat("DD STATUS  : %s-RECOV (T%d Done) | B:%.1f%% S:%.1f%% | Pk:%.1f%%",
                                               statSideCh, statDoneT, liveBuyDdPct, liveSellDdPct, g_eqDdSessionPeakPct);
                  ddStatLeftClr = clrGold;
                 }
               else
                 {
                  ddStatLeftTxt = StringFormat("DD STATUS  : OK | B:%.1f%% S:%.1f%% | AcctDD:$%.0f | Pk:%.1f%%",
                                               liveBuyDdPct, liveSellDdPct, curAcctDdUSD, g_eqDdSessionPeakPct);
                  ddStatLeftClr = (maxSideDdPct > 0.0) ? clrWhite : clrLime;
                 }
     }

// Row 3 (y+60): Chronological Latest DD Event Banner (Hit / Wait / Cleared in Dubai Time)
   string ddBannerTxt = "DD LATEST  : NONE YET";
   color  ddBannerClr = clrSilver;
   datetime leftPendTime = 0;
   if(leftWaitBuy && leftWaitSell)
      leftPendTime = MathMax(g_eqDdBuyLastReachTime, g_eqDdSellLastReachTime);
   else
      if(leftWaitBuy)
         leftPendTime = g_eqDdBuyLastReachTime;
      else
         if(leftWaitSell)
            leftPendTime = g_eqDdSellLastReachTime;

   if(!InpEnableEqDdLotReduction)
     {
      if(InpEnableHourlySideLossCut)
        {
         if(g_hourlyPlanDLastHitTime > 0 && g_hourlyPlanDLastHitTime >= g_hourlyPlanCLastHitTime && g_hourlyPlanDLastHitTime >= g_hourlyPlanALastHitTime && g_hourlyPlanDLastHitTime >= g_hourlySideLossLastHitTime)
           {
            string dPlSign = (g_hourlyPlanDLastPL >= 0.0) ? "+" : "-";
            ddBannerTxt = StringFormat("1M PLAN-D  : m%d>%.0f%% +%.1f%% @%s x%d (-%.2fL %s$%.1f)",
                                       g_hourlyPlanDLastHitMinIdx, g_hourlyPlanDLastHitThreshPct,
                                       g_hourlyPlanDLastPct,
                                       FormatDubaiShortDT(g_hourlyPlanDLastHitTime, false),
                                       g_hourlyPlanDLastOrders, g_hourlyPlanDLastLots,
                                       dPlSign, MathAbs(g_hourlyPlanDLastPL));
            ddBannerClr = clrDeepSkyBlue;
           }
         else
            if(g_hourlyPlanCLastHitTime > 0 && g_hourlyPlanCLastHitTime >= g_hourlyPlanALastHitTime && g_hourlyPlanCLastHitTime >= g_hourlySideLossLastHitTime)
              {
               string cPlSign = (g_hourlyPlanCLastPL >= 0.0) ? "+" : "-";
               ddBannerTxt = StringFormat("15M PLAN-C : +%.1f%% ALL @ %s x%d (-%.2fL %s$%.1f)",
                                          g_hourlyPlanCLastPct,
                                          FormatDubaiShortDT(g_hourlyPlanCLastHitTime, true),
                                          g_hourlyPlanCLastOrders, g_hourlyPlanCLastLots,
                                          cPlSign, MathAbs(g_hourlyPlanCLastPL));
               ddBannerClr = clrGold;
              }
            else
               if(g_hourlyPlanALastHitTime > 0 && g_hourlyPlanALastHitTime >= g_hourlySideLossLastHitTime)
                 {
                  string aPlSign = (g_hourlyPlanALastPL >= 0.0) ? "+" : "-";
                  ddBannerTxt = StringFormat("1H PLAN-A  : DAY +%.2f%% ALL @ %s GST | x%d (-%.2fL %s$%.1f)",
                                             g_hourlyPlanALastPct,
                                             FormatDubaiShortDT(g_hourlyPlanALastHitTime, true),
                                             g_hourlyPlanALastOrders, g_hourlyPlanALastLots,
                                             aPlSign, MathAbs(g_hourlyPlanALastPL));
                  ddBannerClr = clrLime;
                 }
               else
                  if(g_hourlySideLossLastHitTime > 0)
                    {
                     string hPlSign = (g_hourlySideLossLastHitPL >= 0.0) ? "+" : "-";
                     ddBannerTxt = StringFormat("1H PLAN-B  : %s %.1f%% (-%.0f%%L) @ %s GST | x%d (-%.2fL %s$%.1f)",
                                                g_hourlySideLossLastHitSide, g_hourlySideLossLastHitPct, InpHourlySideLossCutPct,
                                                FormatDubaiShortDT(g_hourlySideLossLastHitTime, true),
                                                g_hourlySideLossLastHitOrders, g_hourlySideLossLastHitLots,
                                                hPlSign, MathAbs(g_hourlySideLossLastHitPL));
                     ddBannerClr = clrOrangeRed;
                    }
                  else
                    {
                     string bLeftTag = InpEnableHourlyPlanBSideLossCut ? StringFormat("B>%.0f", InpHourlySideLossThresholdPct) : "B:OFF";
                     ddBannerTxt = StringFormat("1H A-D     : NONE | A>%.0f %s C>%.0f D:m%d>%.0f%s Chk:%d/%d/%d",
                                                liveHrlyAThr, bLeftTag,
                                                liveHrlyCThr, liveHrlyDMin, liveHrlyDThr, (hrlyDLockedH ? "L" : "%"),
                                                g_hourlySideLossCheckCount, g_hourlyPlanCCheckCount, g_hourlyPlanDCheckCount);
                     ddBannerClr = hrlyPlanDArmed ? clrDeepSkyBlue : (hrlyPlanCArmed ? clrGold : (hrlyPlanAArmed ? clrLime : (hrlyBreachAny ? clrOrangeRed : clrSilver)));
                    }
        }
      else
        {
         ddBannerTxt = "DD LATEST  : EQ-DD PROTECTION DISABLED";
         ddBannerClr = clrSilver;
        }
     }
   else
      if(leftPendTime > 0 && leftPendTime >= g_eqDdLastHitTime && leftPendTime >= g_eqDdLastResetTime)
        {
         bool   pickWBuy = (leftWaitBuy && (!leftWaitSell || g_eqDdBuyLastReachTime >= g_eqDdSellLastReachTime));
         string wSide    = pickWBuy ? "BUY" : "SELL";
         int    wT       = pickWBuy ? buyTier : sellTier;
         double wPct     = pickWBuy ? liveBuyDdPct : liveSellDdPct;
         double wUsd     = pickWBuy ? liveBuyDdUSD : liveSellDdUSD;
         string wRsn     = pickWBuy ? g_eqDdBuyLastReachReason : g_eqDdSellLastReachReason;
         ddBannerTxt = StringFormat("DD LATEST  : %s T%d WAIT @ %s GST | %.1f%% (-$%.1f) | %s",
                                    wSide, wT, FormatDubaiShortDT(leftPendTime, true), wPct, wUsd, wRsn);
         ddBannerClr = GetEqDdTierColor(wT);
        }
      else
         if(g_eqDdLastResetTime > 0 && g_eqDdLastResetTime > g_eqDdLastHitTime)
           {
            if(g_eqDdLastHitTime > 0)
              {
               string hCh = (g_eqDdLastHitSide != "" ? StringSubstr(g_eqDdLastHitSide, 0, 1) : "?");
               ddBannerTxt = StringFormat("DD LATEST  : %s CLEARED (T%d->OK) @ %s GST | Last:%s-T%d x%d(-%.2fL)",
                                          g_eqDdLastResetSide, g_eqDdLastResetTier, FormatDubaiShortDT(g_eqDdLastResetTime, false),
                                          hCh, g_eqDdLastHitTier, g_eqDdLastHitOrders, g_eqDdLastHitLots);
              }
            else
               ddBannerTxt = StringFormat("DD LATEST  : %s CLEARED (T%d->OK) @ %s GST | Loss Cleared [OK]",
                                          g_eqDdLastResetSide, g_eqDdLastResetTier, FormatDubaiShortDT(g_eqDdLastResetTime, true));
            ddBannerClr = clrLime;
           }
         else
            if(g_eqDdLastHitTime > 0)
              {
               string hitSideLbl = (g_eqDdLastHitSide != "" ? (g_eqDdLastHitSide + " ") : "");
               string okTag      = (!anySideDone && leftTier == 0) ? " [OK]" : "";
               ddBannerTxt = StringFormat("DD LATEST  : %sT%d (-%.0f%%L) @ %s GST | %.1f%% (-$%.1f) | x%d (-%.2fL)%s",
                                          hitSideLbl, g_eqDdLastHitTier, g_eqDdLastHitCutPct,
                                          FormatDubaiShortDT(g_eqDdLastHitTime, true),
                                          g_eqDdLastHitPct, g_eqDdLastHitUSD, g_eqDdLastHitOrders, g_eqDdLastHitLots, okTag);
               ddBannerClr = (!anySideDone && leftTier == 0) ? clrGold : GetEqDdTierColor(g_eqDdLastHitTier);
              }
            else
               if(g_eqDdLastReachTime > 0)
                 {
                  string reachSideLbl = (g_eqDdLastReachSide != "" ? (g_eqDdLastReachSide + " ") : "");
                  string rsnTag       = (g_eqDdLastReachReason != "" ? g_eqDdLastReachReason : "Waiting Elig");
                  ddBannerTxt = StringFormat("DD LATEST  : %sT%d REACH @ %s GST | %.1f%% | %s",
                                             reachSideLbl, g_eqDdLastReachTier, FormatDubaiShortDT(g_eqDdLastReachTime, true),
                                             g_eqDdLastReachPct, rsnTag);
                  ddBannerClr = GetEqDdTierColor(g_eqDdLastReachTier);
                 }
               else
                  if(g_drawdownReliefExecuted || g_drawdownReliefArmed)
                    {
                     string rTag = g_drawdownReliefExecuted ? StringFormat("SL SET (Hits:%d)", g_drawdownReliefHitSuccessCount)
                                   : StringFormat("ARMED (Tgt <=$%.0f)", g_drawdownReliefPeakUSD * (1.0 - InpDrawdownReliefPercent));
                     if(g_eqDdDailyResetTime > 0)
                        ddBannerTxt = StringFormat("DD LATEST  : DAY RESET @ %s GST | RLF %s | AcctDD:$%.1f",
                                                   FormatDubaiShortDT(g_eqDdDailyResetTime, false), rTag, curAcctDdUSD);
                     else
                        ddBannerTxt = StringFormat("DD LATEST  : EQ-DD NONE YET | RLF %s | AcctDD:$%.1f", rTag, curAcctDdUSD);
                     ddBannerClr = g_drawdownReliefExecuted ? clrLime : clrGold;
                    }
                  else
                     if(g_eqDdDailyResetTime > 0)
                       {
                        if(g_eqDdPriorDayCuts > 0)
                           ddBannerTxt = StringFormat("DD LATEST  : DAY RESET @ %s GST | Fresh Start (Yday:%d -%.2fL) [OK]",
                                                      FormatDubaiShortDT(g_eqDdDailyResetTime, false),
                                                      g_eqDdPriorDayCuts, g_eqDdPriorDayLotsCut);
                        else
                           ddBannerTxt = StringFormat("DD LATEST  : DAY RESET @ %s GST | Fresh Start [OK]",
                                                      FormatDubaiShortDT(g_eqDdDailyResetTime, false));
                        ddBannerClr = clrLime;
                       }
                     else
                        if(g_drawdownReliefPeakUSD > 0.0)
                          {
                           double rMult = (balancelomultipler > 0) ? balancelomultipler : 1.0;
                           double rReq  = (InpDrawdownReliefMinPeakUSD > 0.0 ? InpDrawdownReliefMinPeakUSD * rMult : 100.0 * rMult);
                           string rTag  = StringFormat("TRACK $%.0f/$%.0f", g_drawdownReliefPeakUSD, rReq);
                           ddBannerTxt = StringFormat("DD LATEST  : EQ-DD NONE YET | RLF %s | AcctDD:$%.1f", rTag, curAcctDdUSD);
                           ddBannerClr = clrDeepSkyBlue;
                          }
                        else
                          {
                           int    firstTier   = InpEqDdEnableTier1 ? 1 : 2;
                           double firstThresh = InpEqDdEnableTier1 ? InpEqDdTier1Pct : InpEqDdTier2Pct;
                           double firstCut    = InpEqDdEnableTier1 ? InpEqDdTier1CutPct : InpEqDdTier2CutPct;
                           ddBannerTxt = StringFormat("DD LATEST  : NONE YET | Per-Side T%d@%.0f%% (-%.0f%%L) .. T%d@%.0f%% Armed",
                                                      firstTier, firstThresh, firstCut, InpEqDdMaxTier, GetEqDdTierThresholdPct(InpEqDdMaxTier));
                           ddBannerClr = clrSilver;
                          }

// Dubai Time & Night-Close Status Bars
   datetime dNowServer = TimeCurrent();
   datetime dDubaiTime = (dNowServer > 0) ? (dNowServer + (ServerToDubaiOffsetHours * 3600)) : 0;
   string   dDubaiClk  = (dDubaiTime > 0) ? TimeToString(dDubaiTime, TIME_DATE|TIME_MINUTES) : "----.--.-- --:--";
   string   dSrvClk    = (dNowServer > 0) ? TimeToString(dNowServer, TIME_MINUTES) : "--:--";
   int      dDubaiHr   = (dDubaiTime > 0) ? TimeHour(dDubaiTime) : 0;
   int      dDubaiMin  = (dDubaiTime > 0) ? TimeMinute(dDubaiTime) : 0;
   int      dDubaiMod  = dDubaiHr * 60 + dDubaiMin;
   int      dDubaiDay  = (dDubaiTime > 0) ? GetDubai16TradingDayKey(dDubaiTime) : -1;
   int      dStartMod  = InpDubaiNightCloseStartHour * 60;
   int      dEndMod    = InpDubaiNightCloseEndHour   * 60;
   int      dForceMod  = InpDubaiNightForceCloseHour * 60 + InpDubaiNightForceCloseMinute;
   bool     dInNight   = false;
   if(dDubaiTime > 0)
     {
      if(InpDubaiNightCloseStartHour < InpDubaiNightCloseEndHour)
         dInNight = (dDubaiHr >= InpDubaiNightCloseStartHour && dDubaiHr < InpDubaiNightCloseEndHour);
      else
         if(InpDubaiNightCloseStartHour > InpDubaiNightCloseEndHour)
            dInNight = (dDubaiHr >= InpDubaiNightCloseStartHour || dDubaiHr < InpDubaiNightCloseEndHour);
         else
            dInNight = (dDubaiHr == InpDubaiNightCloseStartHour);
     }
   bool dInForce = false;
   bool dForceInWindow = false;
   if(InpEnableDubaiNightForceCloseAll)
     {
      if(dStartMod < dEndMod)
         dForceInWindow = (dForceMod >= dStartMod && dForceMod < dEndMod);
      else
         if(dStartMod > dEndMod)
            dForceInWindow = (dForceMod >= dStartMod || dForceMod < dEndMod);
         else
            dForceInWindow = (InpDubaiNightForceCloseHour == InpDubaiNightCloseStartHour);
     }
   bool dForceActive = (InpEnableDubaiNightForceCloseAll && dForceInWindow);
   if(dInNight && dForceActive)
     {
      if(dStartMod <= dEndMod)
         dInForce = (dDubaiMod >= dForceMod);
      else
         if(dForceMod >= dStartMod)
            dInForce = (dDubaiMod >= dForceMod || dDubaiMod < dEndMod);
         else
            dInForce = (dDubaiMod >= dForceMod && dDubaiMod < dEndMod);
     }
   double dAbsAng   = MathAbs(GetEmaAngleDegrees(30));
   bool   dAngOk    = (!InpEnableDubaiNightEmaAngleFilter ||
                       (dAbsAng + 1e-9 >= InpDubaiNightMinEmaAngleDeg &&
                        dAbsAng - 1e-9 <= InpDubaiNightMaxEmaAngleDeg));
   double dOpenEq   = (g_dubaiDayOpeningEquity > 0.0 && g_dubaiNightCloseDayKey == dDubaiDay)
                      ? g_dubaiDayOpeningEquity : liveEq;
   double dDayEqPct = (dOpenEq > 0.0) ? (((liveEq - dOpenEq) / dOpenEq) * 100.0) : 0.0;
   bool   dDayEqHit = (InpEnableDubaiNightDayProfitClose && dOpenEq > 0.0 && dDayEqPct > InpDubaiNightDayProfitPct);
   string dSign     = (dDayEqPct >= 0.0) ? "+" : "";
   double dDayTgtEq = (dOpenEq > 0.0) ? (dOpenEq * (1.0 + InpDubaiNightDayProfitPct / 100.0)) : 0.0;

   bool   dSameDayKey    = (g_dubaiNightCloseDayKey == dDubaiDay);
   int    dCutsTodayDisp = dSameDayKey ? g_dubaiNightCutCountToday : 0;
   int    dCooldownSec   = MathMax(60, InpDubaiNightCutIntervalMinutes * 60);
   bool   dCooldownOn    = (dSameDayKey && g_dubaiNightLastCutTime > 0 && dNowServer >= g_dubaiNightLastCutTime &&
                            (dNowServer - g_dubaiNightLastCutTime) < dCooldownSec);
   int    dCoolRemSec    = dCooldownOn ? MathMax(0, dCooldownSec - (int)(dNowServer - g_dubaiNightLastCutTime)) : 0;
   bool   dOneSideZero   = (buyCount == 0 && sellCount > 0) || (sellCount == 0 && buyCount > 0);
   string dZeroSideStr   = (buyCount == 0) ? "BUY" : "SELL";
   int    dActiveOrdCnt  = (buyCount > 0) ? buyCount : sellCount;
   int    dActiveSplit   = (buyCount == 0) ? splittableSellCount : splittableBuyCount;
   string dCloseClk      = (g_dubaiNightCloseLastHitTime > 0)
                           ? TimeToString(g_dubaiNightCloseLastHitTime + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES|TIME_SECONDS)
                           : "--:--:--";
   string dCutClk        = (g_dubaiNightLastCutTime > 0)
                           ? TimeToString(g_dubaiNightLastCutTime + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES|TIME_SECONDS)
                           : "--:--:--";
   string dCutMinClk     = (g_dubaiNightLastCutTime > 0)
                           ? TimeToString(g_dubaiNightLastCutTime + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES)
                           : "--:--";

   string leftDubaiTimeTxt = StringFormat("DUBAI TIME : %s", dDubaiClk);
   color  leftDubaiTimeClr = clrAqua;
   string leftDubaiStatTxt = InpEnableDubaiNightDayProfitClose
                             ? StringFormat("Srv:%s | Open:$%.0f (%s%.1f%%/%.0f%%) | |Ang|:%.2f",
                                   dSrvClk, dOpenEq, dSign, dDayEqPct, InpDubaiNightDayProfitPct, dAbsAng)
                             : StringFormat("Srv:%s | Open:$%.0f (%s%.1f%%) | |Ang|:%.2f",
                                   dSrvClk, dOpenEq, dSign, dDayEqPct, dAbsAng);
   color  leftDubaiStatClr = dDayEqHit ? clrLime : (dAngOk ? clrAqua : clrSilver);

   string nightLeftTxt  = "";
   color  nightLeftClr  = clrLightGray;
   string nightRightTxt = "";
   color  nightRightClr = clrLightGray;

   if(!InpEnableDubaiNightOneSideCloseAll)
     {
      leftDubaiStatClr = clrSilver;
      nightLeftTxt     = StringFormat("NIGHT CLOSE: OFF (%02d-%02d GST | Enable=false)",
                                      InpDubaiNightCloseStartHour, InpDubaiNightCloseEndHour);
      nightLeftClr     = clrSilver;
      nightRightTxt    = "Path-A/B Off";
      nightRightClr    = clrSilver;
     }
   else
      if(g_dubaiNightCloseDoneToday && g_dubaiNightCloseDayKey == dDubaiDay)
        {
         leftDubaiTimeClr = clrGold;
         leftDubaiStatClr = clrGold;
         if(g_dubaiNightLastCloseTag != "")
           {
            if(g_dubaiNightLastCloseOrders > 0)
              {
               string cPlSign = (g_dubaiNightLastClosePL >= 0.0) ? "+" : "-";
               nightLeftTxt   = StringFormat("NIGHT CLOSE: DONE[%s] @%s x%d -%.2fL %s$%.1f",
                                             g_dubaiNightLastCloseTag, dCloseClk,
                                             g_dubaiNightLastCloseOrders, g_dubaiNightLastCloseLots,
                                             cPlSign, MathAbs(g_dubaiNightLastClosePL));
              }
            else
               nightLeftTxt = StringFormat("NIGHT CLOSE: DONE[%s] @%s GST | 0 Ord Closed",
                                           g_dubaiNightLastCloseTag, dCloseClk);
           }
         else
            nightLeftTxt = StringFormat("NIGHT CLOSE: DONE TODAY @ %s GST | Locked 1x/Day", dCloseClk);
         nightLeftClr  = clrGold;
         nightRightTxt = (g_dubaiNightCutCountToday > 0)
                         ? StringFormat("Cuts:%d | Reset 00:00", g_dubaiNightCutCountToday)
                         : "1x Done | Reset 00:00";
         nightRightClr = clrGold;
        }
      else
         if(dInNight && g_dubaiNightCloseRetryPending)
           {
            leftDubaiTimeClr = clrTomato;
            leftDubaiStatClr = clrTomato;
            nightLeftTxt     = StringFormat("NIGHT CLOSE: RETRY CLOSE ALL | Open:%d (B:%d S:%d)",
                                            buyCount + sellCount, buyCount, sellCount);
            nightLeftClr     = clrTomato;
            nightRightTxt    = "Partial Retry";
            nightRightClr    = clrTomato;
           }
         else
            if(dInNight && dDayEqHit)
              {
               leftDubaiTimeClr = clrLime;
               leftDubaiStatClr = clrLime;
               nightLeftTxt     = StringFormat("NIGHT CLOSE: PATH-A DAY %s%.1f%%>%.0f%% -> CLOSE ALL (%d)",
                                               dSign, dDayEqPct, InpDubaiNightDayProfitPct, buyCount + sellCount);
               nightLeftClr     = clrLime;
               nightRightTxt    = StringFormat("Tgt:>$%.0f [HIT]", dDayTgtEq);
               nightRightClr    = clrLime;
              }
            else
               if(dInForce)
                 {
                  if(dAngOk)
                    {
                     if((buyCount + sellCount) > 0)
                       {
                        leftDubaiTimeClr = clrTomato;
                        leftDubaiStatClr = clrTomato;
                        nightLeftTxt     = StringFormat("NIGHT CLOSE: %02d:%02d FORCE ALL | Close %d Ord (%.2fL)",
                                                        InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute,
                                                        buyCount + sellCount, buyLots + sellLots);
                        nightLeftClr     = clrTomato;
                        nightRightTxt    = StringFormat("Cuts:%d | |Ang|:%.2f", g_dubaiNightCutCountToday, dAbsAng);
                        nightRightClr    = clrTomato;
                       }
                     else
                       {
                        leftDubaiTimeClr = clrDeepSkyBlue;
                        leftDubaiStatClr = clrDeepSkyBlue;
                        nightLeftTxt     = StringFormat("NIGHT CLOSE: %02d:%02d FORCE ARMED | No Open Orders (0)",
                                                        InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute);
                        nightLeftClr     = clrDeepSkyBlue;
                        nightRightTxt    = StringFormat("|Ang|:%.2f <= %.1f", dAbsAng, InpDubaiNightMaxEmaAngleDeg);
                        nightRightClr    = clrDeepSkyBlue;
                       }
                    }
                  else
                    {
                     leftDubaiTimeClr = clrGold;
                     leftDubaiStatClr = clrGold;
                     nightLeftTxt     = StringFormat("NIGHT CLOSE: %02d:%02d WAIT ANG | |%.2f| (%.0f-%.0f)",
                                                     InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute,
                                                     dAbsAng, InpDubaiNightMinEmaAngleDeg, InpDubaiNightMaxEmaAngleDeg);
                     nightLeftClr     = clrGold;
                     nightRightTxt    = InpEnableDubaiNightDayProfitClose
                                        ? StringFormat("Cuts:%d | Tgt:>$%.0f", g_dubaiNightCutCountToday, dDayTgtEq)
                                        : StringFormat("Cuts:%d | 0..%.1f deg", g_dubaiNightCutCountToday, InpDubaiNightMaxEmaAngleDeg);
                     nightRightClr    = clrSilver;
                    }
                 }
               else
                  if(dInNight)
                    {
                     if(!dAngOk)
                       {
                        leftDubaiTimeClr = clrGold;
                        leftDubaiStatClr = clrGold;
                        if(g_dubaiNightCutCountToday > 0 && g_dubaiNightLastCutLots > 0.0)
                           nightLeftTxt = StringFormat("NIGHT CLOSE: HOLD |Ang|:%.2f | Last:CUT#%d @ %s",
                                                       dAbsAng, g_dubaiNightCutCountToday, dCutMinClk);
                        else
                           nightLeftTxt = StringFormat("NIGHT CLOSE: HOLD |Ang|:%.2f (Need %.0f-%.0f | B:%d S:%d)",
                                                       dAbsAng, InpDubaiNightMinEmaAngleDeg, InpDubaiNightMaxEmaAngleDeg,
                                                       buyCount, sellCount);
                        nightLeftClr = clrGold;
                        if(dCooldownOn)
                           nightRightTxt = dForceActive
                                           ? StringFormat("Cool:%02dm%02ds | %02d:%02d",
                                                          dCoolRemSec / 60, dCoolRemSec % 60,
                                                          InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                           : StringFormat("Cool:%02dm%02ds | End %02d:00",
                                                          dCoolRemSec / 60, dCoolRemSec % 60, InpDubaiNightCloseEndHour);
                        else
                           if(InpEnableDubaiNightDayProfitClose)
                              nightRightTxt = dForceActive
                                              ? StringFormat("Tgt:>$%.0f | %02d:%02d ALL",
                                                             dDayTgtEq, InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                              : StringFormat("Tgt:>$%.0f | End %02d:00", dDayTgtEq, InpDubaiNightCloseEndHour);
                           else
                              nightRightTxt = dForceActive
                                              ? StringFormat("Need %.0f-%.0f | %02d:%02d",
                                                             InpDubaiNightMinEmaAngleDeg, InpDubaiNightMaxEmaAngleDeg,
                                                             InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                              : StringFormat("Need %.0f-%.0f | End %02d:00",
                                                             InpDubaiNightMinEmaAngleDeg, InpDubaiNightMaxEmaAngleDeg, InpDubaiNightCloseEndHour);
                        nightRightClr = dCooldownOn ? clrDeepSkyBlue : clrSilver;
                       }
                     else
                        if(!dOneSideZero)
                          {
                           if(buyCount == 0 && sellCount == 0)
                             {
                              leftDubaiTimeClr = clrDeepSkyBlue;
                              leftDubaiStatClr = clrDeepSkyBlue;
                              if(g_dubaiNightCutCountToday > 0 && g_dubaiNightLastCutLots > 0.0)
                                 nightLeftTxt = StringFormat("NIGHT CLOSE: OPEN:0 | Last:CUT#%d %s=0 @%s -%.2fL",
                                                             g_dubaiNightCutCountToday, g_dubaiNightLastCutZeroSide,
                                                             dCutMinClk, g_dubaiNightLastCutLots);
                              else
                                 nightLeftTxt = StringFormat("NIGHT CLOSE: IN WINDOW %02d-%02d | Open:0 (Armed)",
                                                             InpDubaiNightCloseStartHour, InpDubaiNightCloseEndHour);
                              nightLeftClr = clrDeepSkyBlue;
                             }
                           else
                             {
                              leftDubaiTimeClr = clrAqua;
                              leftDubaiStatClr = clrAqua;
                              if(g_dubaiNightCutCountToday > 0 && g_dubaiNightLastCutLots > 0.0)
                                 nightLeftTxt = StringFormat("NIGHT CLOSE: WAIT 1-SIDE=0 (B:%d S:%d) | CUT#%d @%s",
                                                             buyCount, sellCount, g_dubaiNightCutCountToday, dCutMinClk);
                              else
                                 nightLeftTxt = StringFormat("NIGHT CLOSE: WAIT 1-SIDE=0 (B:%d S:%d | Need B=0/S=0)",
                                                             buyCount, sellCount);
                              nightLeftClr = clrSilver;
                             }
                           if(dCooldownOn)
                              nightRightTxt = dForceActive
                                              ? StringFormat("Cool:%02dm%02ds | %02d:%02d",
                                                             dCoolRemSec / 60, dCoolRemSec % 60,
                                                             InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                              : StringFormat("Cool:%02dm%02ds | End %02d:00",
                                                             dCoolRemSec / 60, dCoolRemSec % 60, InpDubaiNightCloseEndHour);
                           else
                              if(InpEnableDubaiNightDayProfitClose)
                                 nightRightTxt = dForceActive
                                                 ? StringFormat("Tgt:>$%.0f | %02d:%02d ALL",
                                                                dDayTgtEq, InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                                 : StringFormat("Tgt:>$%.0f | 1-Side=0", dDayTgtEq);
                              else
                                 nightRightTxt = dForceActive
                                                 ? StringFormat("-%.0f%%/%dm | %02d:%02d ALL",
                                                                InpDubaiNightPartialCutPct, InpDubaiNightCutIntervalMinutes,
                                                                InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                                 : StringFormat("-%.0f%%/%dm | 1-Side=0",
                                                                InpDubaiNightPartialCutPct, InpDubaiNightCutIntervalMinutes);
                           nightRightClr = dCooldownOn ? clrDeepSkyBlue : clrLightGray;
                          }
                        else
                           if(dCooldownOn)
                             {
                              leftDubaiTimeClr = clrDeepSkyBlue;
                              leftDubaiStatClr = clrDeepSkyBlue;
                              if(g_dubaiNightLastCutLots > 0.0)
                                {
                                 string cutPlSign = (g_dubaiNightLastCutPL >= 0.0) ? "+" : "-";
                                 nightLeftTxt = StringFormat("NIGHT CLOSE: CUT#%d %s=0 @%s x%d -%.2fL %s$%.1f",
                                                             g_dubaiNightCutCountToday, g_dubaiNightLastCutZeroSide,
                                                             dCutClk, g_dubaiNightLastCutOrders, g_dubaiNightLastCutLots,
                                                             cutPlSign, MathAbs(g_dubaiNightLastCutPL));
                                }
                              else
                                 nightLeftTxt = StringFormat("NIGHT CLOSE: CUT#%d COOLDOWN @%s GST | %s=0",
                                                             g_dubaiNightCutCountToday, dCutClk, dZeroSideStr);
                              nightLeftClr = clrDeepSkyBlue;
                              if(dActiveSplit == 0)
                                 nightRightTxt = dForceActive
                                                 ? StringFormat("Nxt:%02dm%02ds MinL %02d:%02d", dCoolRemSec / 60, dCoolRemSec % 60,
                                                                InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                                 : StringFormat("Nxt:%02dm%02ds | MinLot", dCoolRemSec / 60, dCoolRemSec % 60);
                              else
                                 nightRightTxt = dForceActive
                                                 ? StringFormat("Nxt:%02dm%02ds | All %02d:%02d", dCoolRemSec / 60, dCoolRemSec % 60,
                                                                InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                                 : StringFormat("Nxt:%02dm%02ds | -%.0f%%/%dm", dCoolRemSec / 60, dCoolRemSec % 60,
                                                                InpDubaiNightPartialCutPct, InpDubaiNightCutIntervalMinutes);
                              nightRightClr = clrDeepSkyBlue;
                             }
                           else
                              if(dActiveSplit == 0)
                                {
                                 leftDubaiTimeClr = clrAqua;
                                 leftDubaiStatClr = clrAqua;
                                 if(dCutsTodayDisp > 0)
                                    nightLeftTxt = StringFormat("NIGHT CLOSE: MINLOT KEPT %s=0 | CUT#%d (%d Ord@Min)",
                                                                dZeroSideStr, dCutsTodayDisp, dActiveOrdCnt);
                                 else
                                    nightLeftTxt = dForceActive
                                                   ? StringFormat("NIGHT CLOSE: MINLOT KEPT %s=0 (%d Ord@Min -> %02d:%02d)",
                                                                  dZeroSideStr, dActiveOrdCnt,
                                                                  InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                                   : StringFormat("NIGHT CLOSE: MINLOT KEPT %s=0 (%d Ord@Min)",
                                                                  dZeroSideStr, dActiveOrdCnt);
                                 nightLeftClr  = clrAqua;
                                 if(dForceActive && InpEnableDubaiNightDayProfitClose && dOpenEq > 0.0)
                                    nightRightTxt = StringFormat("Final %02d:%02d | Tgt:$%.0f",
                                                                 InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute, dDayTgtEq);
                                 else
                                    if(dForceActive)
                                       nightRightTxt = StringFormat("Final %02d:%02d | Cuts:%d",
                                                                    InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute, dCutsTodayDisp);
                                    else
                                       nightRightTxt = StringFormat("Cuts:%d Skip:%d", dCutsTodayDisp, g_dubaiNightLastCutSkippedMin);
                                 nightRightClr = clrGold;
                                }
                              else
                                {
                                 leftDubaiTimeClr = clrOrange;
                                 leftDubaiStatClr = clrOrange;
                                 nightLeftTxt     = StringFormat("NIGHT CLOSE: PATH-B ARMED %s=0 | Cut:%d/%d -%.0f%%/%dm",
                                                                 dZeroSideStr, dActiveSplit, dActiveOrdCnt,
                                                                 InpDubaiNightPartialCutPct, InpDubaiNightCutIntervalMinutes);
                                 nightLeftClr     = clrOrange;
                                 nightRightTxt    = dForceActive
                                                    ? StringFormat("Cuts:%d | %02d:%02d ALL",
                                                                   g_dubaiNightCutCountToday, InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                                    : StringFormat("Cuts:%d | End %02d:00",
                                                                   g_dubaiNightCutCountToday, InpDubaiNightCloseEndHour);
                                 nightRightClr    = clrOrange;
                                }
                    }
                  else
                    {
                     int minsToWin = (dDubaiTime > 0) ? ((dStartMod - dDubaiMod + 1440) % 1440) : 0;
                     if(minsToWin == 0 && dDubaiTime > 0)
                        minsToWin = 1440;
                     int hToWin = minsToWin / 60;
                     int mToWin = minsToWin % 60;
                     if(g_dubaiNightLastResetTime > 0)
                        nightLeftTxt = StringFormat("NIGHT CLOSE: %02d-%02d READY in %dh%02dm | Rst %s [OK]",
                                                    InpDubaiNightCloseStartHour, InpDubaiNightCloseEndHour,
                                                    hToWin, mToWin, FormatDubaiShortDT(g_dubaiNightLastResetTime, false));
                     else
                        nightLeftTxt = StringFormat("NIGHT CLOSE: %02d-%02d READY in %dh%02dm | Path-B -%.0f%%/%dm",
                                                    InpDubaiNightCloseStartHour, InpDubaiNightCloseEndHour,
                                                    hToWin, mToWin, InpDubaiNightPartialCutPct, InpDubaiNightCutIntervalMinutes);
                     nightLeftClr = clrLightGray;
                     if(InpEnableDubaiNightDayProfitClose && dOpenEq > 0.0)
                        nightRightTxt = dForceActive
                                        ? StringFormat("Tgt:>$%.0f | %02d:%02d ALL",
                                                       dDayTgtEq, InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                        : StringFormat("Tgt:>$%.0f | 1-Side=0", dDayTgtEq);
                     else
                        nightRightTxt = dForceActive
                                        ? StringFormat("Ang 0-%.0f | %02d:%02d ALL",
                                                       InpDubaiNightMaxEmaAngleDeg, InpDubaiNightForceCloseHour, InpDubaiNightForceCloseMinute)
                                        : StringFormat("Ang 0-%.0f | -%.0f%%/%dm",
                                                       InpDubaiNightMaxEmaAngleDeg, InpDubaiNightPartialCutPct, InpDubaiNightCutIntervalMinutes);
                     nightRightClr = clrSilver;
                    }

// ===== DAY EQUITY TARGET BAR =====
   string deqLeftTxt  = "";
   color  deqTxtClr   = clrSilver;
   string deqRightTxt = "";
   string deqCloseInfoTxt = "";
   string deqFloorInfoTxt = "";
   color  deqRightClr = clrSilver;
   color  deqBarClr   = C'18,22,34';
   BuildDayEquityTargetBarData(true, deqLeftTxt, deqTxtClr, deqRightTxt, deqRightClr,
                               deqCloseInfoTxt, deqFloorInfoTxt, deqBarClr);

   double pGapLeftMid    = (Bid > 0.0 && Ask > 0.0) ? ((Bid + Ask) * 0.5)
                           : ((Bars > 0 && Close[0] > 0.0) ? Close[0] : Bid);
   double pGapLeftAnc    = (g_priceGapCloseAnchorPrice > 0.0) ? g_priceGapCloseAnchorPrice : GetEmaFlipPrice();
   double pGapLeftRaw    = (pGapLeftAnc > 0.0 && pGapLeftMid > 0.0) ? MathAbs(pGapLeftMid - pGapLeftAnc) : 0.0;
   double pGapLeftReq    = (InpPriceGapCloseRawGap > 0.0) ? InpPriceGapCloseRawGap : 1000.0;
   double pGapLeftPctReq = (InpPriceGapCloseDayProfitPct > 0.0) ? InpPriceGapCloseDayProfitPct : 5.0;
   bool   pGapLeftArmed  = (InpEnablePriceGapDayProfitClose && pGapLeftRaw > pGapLeftReq && dOpenEq > 0.0 && dDayEqPct > pGapLeftPctReq);
   bool   pGapAtFlipAnc  = (g_priceGapCloseSourceFlipPx > 0.0 && MathAbs(pGapLeftAnc - g_priceGapCloseSourceFlipPx) <= MathMax(Point, 0.5));
   string pGapAncTag     = pGapAtFlipAnc ? "Flip" : "Next";

   string pGapLeftTxt  = "";
   color  pGapLeftClr  = clrLightGray;
   string pGapRightTxt = "";
   color  pGapRightClr = clrSilver;

   if(!InpEnablePriceGapDayProfitClose)
     {
      pGapLeftTxt  = StringFormat("GAP CLOSE  : OFF (Raw>%.0f & DayEq>%.0f%%)", pGapLeftReq, pGapLeftPctReq);
      pGapLeftClr  = clrSilver;
      pGapRightTxt = "Disabled";
      pGapRightClr = clrSilver;
     }
   else
      if(pGapLeftArmed)
        {
         pGapLeftTxt  = StringFormat("GAP CLOSE  : ARMED Anc %s | Gap %.1f/%.0f | DayEq:%s%.1f%%>%.0f%%",
                                     DoubleToString(pGapLeftAnc, Digits), pGapLeftRaw, pGapLeftReq,
                                     dSign, dDayEqPct, pGapLeftPctReq);
         pGapLeftClr  = clrLime;
         pGapRightTxt = StringFormat("Hits:%d CLOSE ALL", g_priceGapCloseTotalSweeps);
         pGapRightClr = clrLime;
        }
      else
         if(g_priceGapCloseLastHitTime > 0)
           {
            pGapLeftTxt  = StringFormat("GAP CLOSE  : Anc %s (%s) Gap %.1f/%.0f | Last x%d -%.2fL @%s",
                                        DoubleToString(pGapLeftAnc, Digits), pGapAncTag,
                                        pGapLeftRaw, pGapLeftReq,
                                        g_priceGapCloseLastOrders, g_priceGapCloseLastLots,
                                        FormatDubaiShortDT(g_priceGapCloseLastHitTime, false));
            pGapLeftClr  = clrAqua;
            pGapRightTxt = StringFormat("Hits:%d Ord:%d Eq:%s%.1f%%",
                                        g_priceGapCloseTotalSweeps, g_priceGapCloseTotalOrders, dSign, dDayEqPct);
            pGapRightClr = clrAqua;
           }
         else
           {
            pGapLeftTxt  = StringFormat("GAP CLOSE  : Anc %s (%s) | Gap %.1f/%.0f | DayEq:%s%.2f%%/%.0f%%",
                                        DoubleToString(pGapLeftAnc, Digits), pGapAncTag,
                                        pGapLeftRaw, pGapLeftReq, dSign, dDayEqPct, pGapLeftPctReq);
            pGapLeftClr  = clrLightGray;
            pGapRightTxt = StringFormat("Hits:%d Waiting", g_priceGapCloseTotalSweeps);
            pGapRightClr = clrSilver;
           }

   double sLeftEqDdPct  = (liveBal > 0.0 && liveEq < liveBal) ? (((liveBal - liveEq) / liveBal) * 100.0) : 0.0;
   double sLeftActReq   = (InpStepLossActivateSidePct > 0.0) ? InpStepLossActivateSidePct : 10.0;
   double sLeftEmgReq   = (InpStepLossEmergencyDdPct > 0.0) ? InpStepLossEmergencyDdPct : 30.0;
   double sLeftNormGap  = (InpStepLossRawGap > 0.0) ? InpStepLossRawGap : 3000.0;
   double sLeftEmgGap   = (InpStepLossEmergencyRawGap > 0.0) ? InpStepLossEmergencyRawGap : 2000.0;
   bool   sLeftEmerg    = (InpEnableAdversePriceStepLossCut && sLeftEqDdPct > sLeftEmgReq);
   bool   sLeftActive   = (InpEnableAdversePriceStepLossCut && (liveBuyDdPct > sLeftActReq || liveSellDdPct > sLeftActReq));
   string sLossLeftTxt  = "";
   color  sLossLeftClr  = clrLightGray;
   string sLossRightTxt = "";
   color  sLossRightClr = clrSilver;

   if(!InpEnableAdversePriceStepLossCut)
     {
      sLossLeftTxt  = StringFormat("STEP LOSS  : OFF (Adv %.0f/%.0f Cut %.0f%%/%.0f%% + Worst 0.01L)",
                                   sLeftNormGap, sLeftEmgGap, InpStepLossCutPct, InpStepLossEmergencyCutPct);
      sLossLeftClr  = clrSilver;
      sLossRightTxt = "Disabled";
      sLossRightClr = clrSilver;
     }
   else
      if(sLeftEmerg)
        {
         sLossLeftTxt  = StringFormat("STEP LOSS  : EMERGENCY EqDD %.1f%%>%.0f%% | B:%.0f/%.0f S:%.0f/%.0f",
                                      sLeftEqDdPct, sLeftEmgReq,
                                      g_stepLossLastBuyAdv, g_stepLossLastReqBuyGap,
                                      g_stepLossLastSellAdv, g_stepLossLastReqSellGap);
         sLossLeftClr  = clrRed;
         sLossRightTxt = StringFormat("-%.0f%%L + %d Worst 0.01", InpStepLossEmergencyCutPct, InpStepLossEmergMinLotClosePerStep);
         sLossRightClr = clrRed;
        }
      else
         if(g_stepLossLastHitTime > 0)
           {
            sLossLeftTxt  = StringFormat("STEP LOSS  : Last %s#%d @%s | P%d/F%d -%.2fL | B:%.0f S:%.0f",
                                         g_stepLossLastHitSide, g_stepLossTotalSweeps,
                                         FormatDubaiShortDT(g_stepLossLastHitTime, false),
                                         g_stepLossLastHitPartials, g_stepLossLastHitFulls, g_stepLossLastHitLots,
                                         g_stepLossLastBuyAdv, g_stepLossLastSellAdv);
            sLossLeftClr  = clrOrange;
            sLossRightTxt = StringFormat("Sweeps:%d (-%.2fL Tot)", g_stepLossTotalSweeps, g_stepLossTotalLotsCut);
            sLossRightClr = clrOrange;
           }
         else
            if(sLeftActive)
              {
               sLossLeftTxt  = StringFormat("STEP LOSS  : ARMED B:%.1f%% (%.0f/%.0f) S:%.1f%% (%.0f/%.0f)",
                                            liveBuyDdPct, g_stepLossLastBuyAdv, g_stepLossLastReqBuyGap,
                                            liveSellDdPct, g_stepLossLastSellAdv, g_stepLossLastReqSellGap);
               sLossLeftClr  = clrGold;
               sLossRightTxt = StringFormat("-%.0f%%L + %d Worst 0.01", InpStepLossCutPct, InpStepLossMinLotClosePerStep);
               sLossRightClr = clrGold;
              }
            else
              {
               sLossLeftTxt  = StringFormat("STEP LOSS  : MONITOR >%.0f%% Side / %.0f | Emerg >%.0f%% DD / %.0f",
                                            sLeftActReq, sLeftNormGap, sLeftEmgReq, sLeftEmgGap);
               sLossLeftClr  = clrLightGray;
               sLossRightTxt = StringFormat("%.0f%%L + Worst 0.01L", InpStepLossCutPct);
               sLossRightClr = clrSilver;
              }

// ===== DYNAMIC LEFT DASHBOARD BARS (TOGGLEABLE) =====
   curY = y + 38;

   if(InpShowLeftDashHourlyEngineRows)
     {
      CreateLeftLivePanel(LEFT_LIVE_PREFIX+"DD_STATBAR", x, curY, width, 22, C'18,24,34');
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DD_STAT_L", ddStatLeftTxt, tx, curY+5, 8, ddStatLeftClr);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DD_STAT_R", ddStatRightTxt, x+width-186, curY+5, 8, ddStatRightClr);
      curY += 22;

      CreateLeftLivePanel(LEFT_LIVE_PREFIX+"EQDD_HITBAR", x, curY, width, 22, C'14,20,30');
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"EQDD_HITTXT", ddBannerTxt, tx, curY+5, 8, ddBannerClr);
      curY += 22;

      CreateLeftLivePanel(LEFT_LIVE_PREFIX+"DUBAI_BAR", x, curY, width, 22, C'16,28,44');
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DUBAI_TIME", leftDubaiTimeTxt, tx, curY+5, 8, leftDubaiTimeClr);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DUBAI_STAT", leftDubaiStatTxt, x+252, curY+5, 8, leftDubaiStatClr);
      curY += 22;
     }
   else
     {
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DD_STATBAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DD_STAT_L");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DD_STAT_R");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"EQDD_HITBAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"EQDD_HITTXT");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DUBAI_BAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DUBAI_TIME");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DUBAI_STAT");
     }

   if(InpShowLeftDashDayEqTargetRow)
     {
      RenderDayEquityTargetBar(x, curY, width, deqFontSize, deqBarHeight,
                               deqLeftTxt, deqTxtClr, deqRightTxt, deqRightClr, deqBarClr);
      curY += deqBarHeight;
      RenderDayEquityProtectionInfo(x, curY, width, deqFontSize,
                                    deqCloseInfoTxt, deqFloorInfoTxt);
      curY += 44;
     }
   else
     {
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQTGT_BAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQTGT_L");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQTGT_R");
     ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_CLOSE_BAR");
     ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_CLOSE_TXT");
     ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_FLOOR_BAR");
     ObjectDelete(0, LEFT_LIVE_PREFIX+"DEQINFO_FLOOR_TXT");
     }

   if(InpShowLeftDashNightCloseRow)
     {
      CreateLeftLivePanel(LEFT_LIVE_PREFIX+"DUBAI_NIGHTBAR", x, curY, width, 22, C'12,24,38');
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DUBAI_NIGHT_L", nightLeftTxt, tx, curY+5, 8, nightLeftClr);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"DUBAI_NIGHT_R", nightRightTxt, x+width-168, curY+5, 8, nightRightClr);
      curY += 22;
     }
   else
     {
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DUBAI_NIGHTBAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DUBAI_NIGHT_L");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"DUBAI_NIGHT_R");
     }

   if(InpShowLeftDashPriceGapRow)
     {
      CreateLeftLivePanel(LEFT_LIVE_PREFIX+"PGAP_BAR", x, curY, width, 22, C'14,22,36');
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"PGAP_L", pGapLeftTxt, tx, curY+5, 8, pGapLeftClr);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"PGAP_R", pGapRightTxt, x+width-168, curY+5, 8, pGapRightClr);
      curY += 22;
     }
   else
     {
      ObjectDelete(0, LEFT_LIVE_PREFIX+"PGAP_BAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"PGAP_L");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"PGAP_R");
     }

   if(InpShowLeftDashStepLossRow)
     {
      CreateLeftLivePanel(LEFT_LIVE_PREFIX+"SLOSS_BAR", x, curY, width, 22, C'18,22,34');
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"SLOSS_L", sLossLeftTxt, tx, curY+5, 8, sLossLeftClr);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"SLOSS_R", sLossRightTxt, x+width-168, curY+5, 8, sLossRightClr);
      curY += 22;
     }
   else
     {
      ObjectDelete(0, LEFT_LIVE_PREFIX+"SLOSS_BAR");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"SLOSS_L");
      ObjectDelete(0, LEFT_LIVE_PREFIX+"SLOSS_R");
     }

   CreateLeftLivePanel(LEFT_LIVE_PREFIX+"SUMMARYBAR", x, curY, width, 42, C'25,31,42');

// Top Row: Buy Lot and Buy P/L , sell LOT and sell P/l - Net P/L
   string topRowText = "BUY " + DoubleToString(buyLots,2) + " (P/L " + buyPLStr + ") , SELL " + DoubleToString(sellLots,2) + " (P/L " + sellPLStr + ") - NET " + netPLStr;
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"TOTALS", topRowText, tx, curY+7, 9, pnlColor);

// Second Row: Orders Count Summary
   int revMaxCap   = (InpReverse100MaxActiveOrders > 0) ? InpReverse100MaxActiveOrders : 1;
   int revActCnt   = InpEnableReverse100Order ? CountActiveReverse100Orders() : 0;
   string revBadge = InpEnableReverse100Order
                     ? StringFormat("   REV %d/%d H:%d C:%d", revActCnt, revMaxCap, g_rev100TotalOpened, g_rev100StepCutTotalCuts)
                     : "   REV100 OFF";
   string summaryText = "ORDERS " + IntegerToString(total) + "/" + IntegerToString(MaxOpenOrders) +
                        "   BUY " + IntegerToString(buyCount) +
                        "   SELL " + IntegerToString(sellCount) +
                        "   PEND " + IntegerToString(pendingCount) +
                        revBadge;
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"SUMMARY", summaryText, tx, curY+24, 8, clrWhite);
   curY += 42;

   tableHeaderY = curY + 8;
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"HEAD_ID", "ORDER ID", tx, tableHeaderY, 8, clrSilver);
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"HEAD", "TYPE     LOT            SL     GAP      P/L", tx+76, tableHeaderY, 8, clrSilver);
   CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"HEAD_CMT", "COMMENT", tx+340, tableHeaderY, 8, clrSilver);

   orderRowsStartY = tableHeaderY + 20;

   for(int r = rows; r < 24; r++)
     {
      ObjectDelete(0, LEFT_LIVE_PREFIX+"ID"+IntegerToString(r));
      ObjectDelete(0, LEFT_LIVE_PREFIX+"ROW"+IntegerToString(r));
      ObjectDelete(0, LEFT_LIVE_PREFIX+"VERIFY"+IntegerToString(r));
     }

   for(int r = 0; r < rows; r++)
     {
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"ID"+IntegerToString(r), "", tx, orderRowsStartY+(r*20), 8, clrSilver);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"ROW"+IntegerToString(r), "", tx+76, orderRowsStartY+(r*20), 8, clrWhite);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"VERIFY"+IntegerToString(r), "", tx+340, orderRowsStartY+(r*20), 8, clrSilver);
     }

   int row=0;
   for(int j = 0; j < dashOrderCount && row < rows; j++)
     {
      int type = dashOrders[j].type;
      string typeText="";
      if(type==OP_BUY)
         typeText="BUY";
      else
         if(type==OP_SELL)
            typeText="SELL";
         else
            if(type==OP_BUYSTOP)
               typeText="BUY ST";
            else
               if(type==OP_SELLSTOP)
                  typeText="SELL ST";
               else
                  if(type==OP_BUYLIMIT)
                     typeText="BUY LM";
                  else
                     if(type==OP_SELLLIMIT)
                        typeText="SELL LM";

      double lots=dashOrders[j].lots;
      double open=dashOrders[j].openPrice;
      double sl=dashOrders[j].sl;
      double pl=dashOrders[j].pl;

      // SL Column: Displays Previous Display(New Display) -> e.g. 2028(-) or 150(+1.50)
      double slDiffPoints = 0;
      if(sl > 0)
         slDiffPoints = MathAbs(open - sl) / Point / 100;

      double slLockedUSD = 0.0;
      if(sl > 0.0 && (type == OP_BUY || type == OP_SELL))
         slLockedUSD = CalcOrderLockedProfitUSD(type, open, sl, lots);

      string slProfitStr = "-";
      if(slLockedUSD >= 0.005)
         slProfitStr = "+" + DoubleToString(slLockedUSD, 2);

      string slDiffText = "-";
      if(sl > 0)
         slDiffText = DoubleToString(slDiffPoints, 0) + "(" + slProfitStr + ")";

      int currentTicket=dashOrders[j].ticket;
      datetime currentOpenTime=dashOrders[j].openTime;
      datetime bestPrevTime=0;
      int bestPrevTicket=0;
      double prevSameOrderPrice=-1.0;

      for(int k=0; k<dashOrderCount; k++)
        {
         if(k==j)
            continue;
         int prevType=dashOrders[k].type;
         bool sameDir=false;
         if((type==OP_BUY || type==OP_BUYSTOP || type==OP_BUYLIMIT) &&
            (prevType==OP_BUY || prevType==OP_BUYSTOP || prevType==OP_BUYLIMIT))
            sameDir=true;
         else
            if((type==OP_SELL || type==OP_SELLSTOP || type==OP_SELLLIMIT) &&
               (prevType==OP_SELL || prevType==OP_SELLSTOP || prevType==OP_SELLLIMIT))
               sameDir=true;

         if(!sameDir)
            continue;

         datetime ot=dashOrders[k].openTime;
         int tk=dashOrders[k].ticket;
         if(ot<currentOpenTime || (ot==currentOpenTime && tk<currentTicket))
           {
            if(bestPrevTime==0 || ot>bestPrevTime || (ot==bestPrevTime && tk>bestPrevTicket))
              {
               bestPrevTime=ot;
               bestPrevTicket=tk;
               prevSameOrderPrice=dashOrders[k].openPrice;
              }
           }
        }

      string gapText="-";
      if(prevSameOrderPrice>0.0)
        {
         int gapDecimals=(Digits<=2) ? 1 : Digits;
         gapText=DoubleToString(MathAbs(open-prevSameOrderPrice),gapDecimals);
        }

      string plText="-";
      if(type==OP_BUY || type==OP_SELL)
         plText=(pl>=0?"+":"")+DoubleToString(pl,2);

      string verifiedStatus=dashOrders[j].comment;
      color verifiedColor=clrSilver;

      string orderIdText="#"+IntegerToString(currentTicket);
      string rowText=StringFormat("%-7s %5.2f %13s %7s %8s", typeText, lots, slDiffText, gapText, plText);
      color rowColor=clrWhite;
      if(type==OP_BUY)
         rowColor=clrDeepSkyBlue;
      else
         if(type==OP_SELL)
            rowColor=clrTomato;
         else
            rowColor=clrGold;

      if((type==OP_BUY || type==OP_SELL) && pl>0)
         rowColor=clrLime;
      if((type==OP_BUY || type==OP_SELL) && pl<0)
         rowColor=clrOrangeRed;
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"ID"+IntegerToString(row), orderIdText, tx, orderRowsStartY+(row*20), 8, rowColor);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"ROW"+IntegerToString(row), rowText, tx+76, orderRowsStartY+(row*20), 8, rowColor);
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"VERIFY"+IntegerToString(row), verifiedStatus, tx+340, orderRowsStartY+(row*20), 8, verifiedColor);
      row++;
     }
   if(total==0)
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"EMPTY", "NO ACTIVE EA ORDERS", tx, orderRowsStartY, 9, clrSilver);
   else
      CreateLeftLiveLabel(LEFT_LIVE_PREFIX+"EMPTY", "Showing "+IntegerToString(MathMin(total,rows))+" of "+IntegerToString(total)+" orders", tx, orderRowsStartY+(rows*20)+4, 8, clrSilver);
   if(ShowTopCenterDubaiTime)
      UpdateTopCenterDubaiTimeDisplay(force);
   ChartRedraw(0);
  }


//====================================================================
// 4. MAIN RIGHT DASHBOARD DISPLAY
//====================================================================
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void UpdateDashboard(DailyProtectionState &state)
  {
   if(g_dashboardsUserHidden || !ShowDashboard)
      return;

   UpdateOrderCacheIfNeeded();
   int totalOrders   = g_orderCache.totalOrders;
   int buyOrders     = g_orderCache.buyOrders;
   int sellOrders    = g_orderCache.sellOrders;
   int pendingOrders = g_orderCache.buyPending + g_orderCache.sellPending;
   double netProfit  = g_orderCache.buyPL + g_orderCache.sellPL;
   color pnlColor=netProfit>0?clrLime:netProfit<0?clrTomato:clrWhite;
   int currentSSLDirection=GlobalSSLDirection;
   string sslDirection=currentSSLDirection>0?"BUY":currentSSLDirection<0?"SELL":"NONE";
   color sslColor=currentSSLDirection>0?clrDeepSkyBlue:currentSSLDirection<0?clrTomato:clrSilver;
   double ema=iMA(Symbol(),Period(),InpEMA200Period,0,MODE_EMA,PRICE_CLOSE,InpEMAPriceShift);
   string emaState="N/A";
   color emaColor=clrSilver;
   if(ema>0)
     {
      if(Bid>ema)
        {
         emaState="BULLISH";
         emaColor=clrLime;
         EMADirection=1;
        }
      else
         if(Bid<ema)
           {
            emaState="BEARISH";
            emaColor=clrTomato;
            EMADirection=-1;
           }
         else
           {
            emaState="AT EMA";
            emaColor=clrGold;
            EMADirection=0;
           }
     }

   string statusText="READY";
   color statusColor=clrLime;

   if(TradeMonitoringLog!="")
     {
      statusText="PAUSE - Waiting for Angle>2";
      statusColor=clrGold;
     }
   else

      if(!EnableTrading)
        {
         statusText="TRADING DISABLED";
         statusColor=clrTomato;
        }
      else
         if(g_dailyEquityTradingBlocked)
           {
            statusText="DAY TRADING PAUSED";
            statusColor=clrTomato;
           }
         else
            if(TradingHaltedUntilNextFlip)
              {
               statusText="EMA LADDER HALT";
               statusColor=clrTomato;
              }
            else
               if(ServerRecoveryPending)
                 {
                  statusText="SERVER RECOVERY";
                  statusColor=clrGold;
                 }
               else
                  if(!IsConnected())
                    {
                     statusText="NO CONNECTION";
                     statusColor=clrTomato;
                    }
                  else
                     if(IsDailyTradingStopped(state))
                       {
                        statusText="TRADING STOPPED";
                        statusColor=clrTomato;
                       }
                     else
                        if(HasBasketNewOrderLossLimit())
                          {
                           statusText="BASKET RISK LOCK";
                           statusColor=clrOrangeRed;
                          }
                        else
                           if(!ContinueTradingAfterSL && LosingSLCount>=MaxConsecutiveLosingSL && MaxConsecutiveLosingSL>0)
                             {
                              statusText="SL LOSS LIMIT";
                              statusColor=clrTomato;
                             }
                           else
                              if(ProtectedEquityWaitActive)
                                {
                                 statusText="PROTECTED EQUITY WAIT";
                                 statusColor=clrGold;
                                }
                              else
                                 if(EquityResetReEntryPending)
                                   {
                                    statusText="RESET RE-ENTRY PENDING";
                                    statusColor=clrGold;
                                   }
                                 else
                                    if(totalOrders>=MaxOpenOrders)
                                      {
                                       statusText="MAX ORDERS";
                                       statusColor=clrOrangeRed;
                                      }
                                    else
                                       if(buyOrders>0 && sellOrders>0)
                                         {
                                          statusText="HEDGE / MIXED";
                                          statusColor=clrGold;
                                         }
                                       else
                                          if(buyOrders>0)
                                            {
                                             statusText="BUY ACTIVE";
                                             statusColor=clrDeepSkyBlue;
                                            }
                                          else
                                             if(sellOrders>0)
                                               {
                                                statusText="SELL ACTIVE";
                                                statusColor=clrTomato;
                                               }

   double ladderProgress=0;
   if(DayProfitLadderNextTargetEquity>DayProfitLadderProtectionEquity)
     {
      ladderProgress=((AccountEquity()-DayProfitLadderProtectionEquity) / (DayProfitLadderNextTargetEquity-DayProfitLadderProtectionEquity))*100.0;
      if(ladderProgress<0)
         ladderProgress=0;
      if(ladderProgress>100)
         ladderProgress=100;
     }
   double dayPL=AccountEquity()-state.DayStartBalance;
   double dayPLPct=(state.DayStartBalance>0)?(dayPL/state.DayStartBalance)*100.0:0;
   double riskRemaining=BasketNewOrderLossLimitUSD>0 ? BasketNewOrderLossLimitUSD+netProfit : 0;
   if(riskRemaining<0)
      riskRemaining=0;

   string serverText="CONNECTED / OK";
   color serverColor=clrLime;
   if(!IsConnected())
     {
      serverText="NO CONNECTION";
      serverColor=clrTomato;
     }
   else
      if(ServerRecoveryPending)
        {
         serverText="RECOVERY PENDING #"+IntegerToString(ServerRecoveryLastError);
         serverColor=clrGold;
        }
      else
         if(ServerRecoveryLastError!=0)
           {
            serverText="LAST ERROR #"+IntegerToString(ServerRecoveryLastError);
            serverColor=clrGold;
           }

   int x=DashboardRightGap, y=DashboardTopGap, tx=x+12, w=DashboardWidth, panelHeight=950;
   int h1Direction=GetH1Direction();
   int m5Direction=GetM5Direction();
   int dashboardDirection=(currentSSLDirection>0)?1:(currentSSLDirection<0?-1:0);
   string h1Text=h1Direction>0?"BUY":h1Direction<0?"SELL":"NONE";
   string m5Text=m5Direction>0?"BUY":m5Direction<0?"SELL":"NONE";
   bool h1Confirm=(dashboardDirection!=0 && h1Direction==dashboardDirection);
   bool m5Confirm=(dashboardDirection!=0 && m5Direction==dashboardDirection);
   bool emaConfirm=(dashboardDirection!=0 && EMADirection==dashboardDirection);
   bool h1Opposite=(dashboardDirection!=0 && h1Direction==-dashboardDirection);

   double dashboardMomentumDiff=0.0;
   double dashboardMomentumThreshold=MathAbs(Min30MinutePriceDifference);
   bool momentumConfirm=false;
   if(dashboardDirection!=0)
     {
      dashboardMomentumDiff = (dashboardDirection == 1) ? Global30MinDiffBuy : Global30MinDiffSell;
      momentumConfirm=(dashboardDirection==1) ? (dashboardMomentumDiff>dashboardMomentumThreshold) : (dashboardMomentumDiff<-dashboardMomentumThreshold);
     }
   double dashboardATRRatio=GetM5CandleATRRatio();
   bool dashboardExtremeVol=IsExtremeVolatility();

   int dashboardScore=0;
   if(h1Confirm)
      dashboardScore++;
   if(m5Confirm)
      dashboardScore++;
   if(emaConfirm)
      dashboardScore++;
   if(momentumConfirm)
      dashboardScore++;
   GlobalBUYSELLdashboardScore=dashboardScore;

   double dashboardSuggestedLot=0.01;
   if(dashboardScore==1)
      dashboardSuggestedLot=0.01;
   else
      if(dashboardScore==2)
         dashboardSuggestedLot=0.03;
      else
         if(dashboardScore==3)
            dashboardSuggestedLot=0.06;
         else
            if(dashboardScore>=4)
               dashboardSuggestedLot=0.10;

   if(CapLotWhenH1Opposite && h1Opposite)
      dashboardSuggestedLot=MathMin(dashboardSuggestedLot,0.01);
   if(dashboardExtremeVol)
      dashboardSuggestedLot=MathMin(dashboardSuggestedLot,MathAbs(VolatilityLotCap));

   int dayOfWeekDash = TimeDayOfWeek(TimeCurrent());
   if(dayOfWeekDash == 0 || dayOfWeekDash == 6)
      dashboardSuggestedLot = MathMin(dashboardSuggestedLot, 0.02);

   int dashboardLotMultiplier = (balancelomultipler > 0) ? balancelomultipler : 1;
   double dashboardFinalLot=NormalizeLots(MathMin(0.10,dashboardSuggestedLot*dashboardLotMultiplier));

   string h1Mark=h1Confirm?"PASS":(h1Opposite?"OPPOSITE":"NO");
   string m5Mark=m5Confirm?"PASS":"NO";
   string emaMark=emaConfirm?"PASS":"NO";
   string momMark=momentumConfirm?"PASS":"NO";
   color h1Color=h1Confirm?clrLime:(h1Opposite?clrTomato:clrGold);
   color m5Color=m5Confirm?clrLime:clrTomato;
   color emaConfirmColor=emaConfirm?clrLime:clrTomato;
   color momentumColor=momentumConfirm?clrLime:clrTomato;
   string scoreText="SCORE        : "+IntegerToString(dashboardScore)+" / 4  -> LOT "+DoubleToString(dashboardFinalLot,2);
   color scoreColor=(h1Opposite||dashboardExtremeVol)?clrGold:(dashboardScore>=3?clrLime:(dashboardScore>=1?clrGold:clrTomato));

   int checkDir = (currentSSLDirection > 0) ? OP_BUY : OP_SELL;
   string strong = (currentSSLDirection != 0 && IsStrongMomentum(checkDir)) ? "STRONG" : "Normal";

   if(GetCachedPatternDirection()==1)
      strong=strong+" Double";
   else
      if(GetCachedPatternDirection()==-1)
         strong=strong+" - ";

   if(IsEmaWEAKDistanceReduced50PercentFromPeak())
      strong=" Weak";
   else
      strong= " STRONG";

   string txLock="FLIP Step "+DoubleToString(FlipLadderStepUSD*balancelomultipler, 0)+"% Day Stop $"+DoubleToString(DailyEquityStopUSD*GetDailyEquityAmountMultiplier(), 0)+""+" Flip Stop $"+DoubleToString(TargetProfitPerFlipUSD*balancelomultipler, 0)+"";

   if(!g_dashRedesignV5Reset)
     {
      DeleteDashboardObjects();
      g_dashRedesignV5Reset = true;
     }

   if(FlipLadderStepUSD <= 0)
      FlipLadderStepUSD = 5;
   int currEmaLvl = (int)MathFloor(HighestCycleProfitUSD / (FlipLadderStepUSD * balancelomultipler));
   double emaLockedPrf = (currEmaLvl >= 1) ? (currEmaLvl - FlipStepbackLevelCount) * (FlipLadderStepUSD * balancelomultipler) : 0.0;
   double emaNextTarget = (currEmaLvl + 1) * FlipLadderStepUSD * balancelomultipler;
   double totalCycleProfit = profitAfterFlip + GetEAFloatingPL();

// Scan order status for regular baskets, pending orders, recovery orders, and support orders
   int regBuyOrders = 0;
   int regSellOrders = 0;
   double regBuyLots = 0.0;
   double regSellLots = 0.0;
   double regBuyPL = 0.0;
   double regSellPL = 0.0;

   int pendingBuyCount = 0;
   int pendingSellCount = 0;
   double pendingBuyPrice = 0.0;
   double pendingSellPrice = 0.0;

   int recCount = 0;
   int recTicket = 0;
   int recType = -1;
   double recLots = 0.0;
   double recPL = 0.0;

   int flipCount = 0;
   int flipTicket = 0;
   double flipLots = 0.0;
   double flipPL = 0.0;

   for(int ordIdx = OrdersTotal() - 1; ordIdx >= 0; ordIdx--)
     {
      if(!OrderSelect(ordIdx, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      int tkt = OrderTicket();
      string cmt = OrderComment();
      double lts = OrderLots();
      double pl = OrderProfit() + OrderSwap() + OrderCommission();
      double oPrice = OrderOpenPrice();

      if(oType == OP_BUY)
        {
         if(IsAnyRecoveryOrder(tkt, cmt))
           {
            recCount++;
            recTicket = tkt;
            recType = OP_BUY;
            recLots += lts;
            recPL += pl;
           }
         else
            if(IsFLIPBasketSupportOrder(tkt, cmt))
              {
               flipCount++;
               flipTicket = tkt;
               flipLots += lts;
               flipPL += pl;
               regBuyOrders++;
               regBuyLots += lts;
               regBuyPL += pl;
              }
            else
              {
               regBuyOrders++;
               regBuyLots += lts;
               regBuyPL += pl;
              }
        }
      else
         if(oType == OP_SELL)
           {
            if(IsAnyRecoveryOrder(tkt, cmt))
              {
               recCount++;
               recTicket = tkt;
               recType = OP_SELL;
               recLots += lts;
               recPL += pl;
              }
            else
               if(IsFLIPBasketSupportOrder(tkt, cmt))
                 {
                  flipCount++;
                  flipTicket = tkt;
                  flipLots += lts;
                  flipPL += pl;
                  regSellOrders++;
                  regSellLots += lts;
                  regSellPL += pl;
                 }
               else
                 {
                  regSellOrders++;
                  regSellLots += lts;
                  regSellPL += pl;
                 }
           }
         else
            if(oType == OP_BUYSTOP || oType == OP_BUYLIMIT)
              {
               pendingBuyCount++;
               pendingBuyPrice = oPrice;
              }
            else
               if(oType == OP_SELLSTOP || oType == OP_SELLLIMIT)
                 {
                  pendingSellCount++;
                  pendingSellPrice = oPrice;
                 }
     }

   w = MathMax(DashboardWidth, 375);
   panelHeight = 744;
   x = DashboardRightGap;
   y = DashboardTopGap;
   tx = x + 12;

   static bool s_dashBlockDetailV2Reset = false;
   if(!g_dashRedesignV11Reset || !s_dashBlockDetailV2Reset)
     {
      DeleteDashboardObjects();
      g_dashRedesignV11Reset   = true;
      s_dashBlockDetailV2Reset = true;
     }

// Base Background Panel
   CreateDashboardPanel(DASH_PREFIX+"PANEL", x, y, w, panelHeight, C'14,18,24');

// Header Bar
   CreateDashboardPanel(DASH_PREFIX+"HEADER", x, y, w, 36, C'20,55,90');
   string eaTitle = StringFormat("%s | %s %s", glbVersionShort, Symbol(), TimeframeToString(Period()));
   if(StringLen(eaTitle) > 60)
      eaTitle = StringSubstr(eaTitle, 0, 58) + "..";
   if(InpHideBidAskRightDashboard)
     {
      CreateDashboardLabel(DASH_PREFIX+"TITLE", eaTitle, tx, y+10, 9, clrWhite);
      ObjectDelete(0, DASH_PREFIX+"PRICE");
     }
   else
     {
      CreateDashboardLabel(DASH_PREFIX+"TITLE", eaTitle, tx, y+4, 9, clrWhite);
      string priceStatus = StringFormat("BID: %." + IntegerToString(Digits) + "f | ASK: %." + IntegerToString(Digits) + "f | SPR: %d pts", Bid, Ask, (int)MarketInfo(Symbol(), MODE_SPREAD));
      CreateDashboardLabel(DASH_PREFIX+"PRICE", priceStatus, tx, y+19, 8, clrLightGray);
     }
   ObjectSetString(0, DASH_PREFIX+"TITLE", OBJPROP_TOOLTIP, glbVersion);

// Status Line
   string typeTag = " | " + GetThreeTypeActiveStatusDisplay();
   color dispStatusColor = (IsType3SpikeActive()) ? clrOrangeRed : ((InpEnableTwoRegimeSystem && g_currentTradingRegime == REGIME_2_CRISIS_CLIMAX) ? clrOrangeRed : statusColor);
   CreateDashboardLabel(DASH_PREFIX+"STATUS", "EA STATUS   : " + statusText + typeTag, tx, y+39, 9, dispStatusColor);

// ==========================================================
// SECTION 1: CAPITAL & EQUITY TARGETS
// ==========================================================
   CreateDashboardPanel(DASH_PREFIX+"SEC_ACC", x, y+58, w, 18, C'28,38,50');
   CreateDashboardLabel(DASH_PREFIX+"ACC_H", "--- CAPITAL & EQUITY TARGETS ---", tx, y+60, 8, clrAqua);

   string balEqStr = StringFormat("BALANCE / EQ: $%.2f / $%.2f (%dX)", AccountBalance(), AccountEquity(), balancelomultipler);
   CreateDashboardLabel(DASH_PREFIX+"BALEQ", balEqStr, tx, y+78, 8, clrWhite);

// Live Withdrawal Advisor
   double curBal = AccountBalance();
   double curEq = AccountEquity();
   double effectiveCap = MathMin(curBal, curEq);
   double safeWorkingBuffer = MathMax(MinimumOpeningBalanceUSD, InpMinSafeWorkingCapital);
   if(safeWorkingBuffer <= 0.0)
      safeWorkingBuffer = 500.0;

   double maxSafeWithdraw = MathMax(0.0, effectiveCap - safeWorkingBuffer);
   double recWithdraw = 0.0;
   string wdNote = "";
   color wdColor = clrSilver;

   bool isFlatAccount = (totalOrders == 0 && regBuyOrders == 0 && regSellOrders == 0 && recCount == 0);

   if(maxSafeWithdraw <= 0.0)
     {
      recWithdraw = 0.0;
      wdNote = StringFormat("[Cushion < $%.0f]", safeWorkingBuffer);
      wdColor = clrSilver;
     }
   else
      if(effectiveCap >= (safeWorkingBuffer * 2.0) && maxSafeWithdraw >= safeWorkingBuffer)
        {
         recWithdraw = safeWorkingBuffer;
         wdNote = isFlatAccount ? "[RECOUP SEED: READY]" : "[RECOUP SEED: WAIT]";
         wdColor = isFlatAccount ? clrLime : clrGold;
        }
      else
         if(maxSafeWithdraw >= 50.0)
           {
            recWithdraw = MathFloor(maxSafeWithdraw / 25.0) * 25.0;
            if(recWithdraw < 25.0)
               recWithdraw = maxSafeWithdraw;
            wdNote = isFlatAccount ? "[HARVEST: READY]" : "[HARVEST: WAIT]";
            wdColor = isFlatAccount ? clrLime : clrGold;
           }
         else
           {
            recWithdraw = maxSafeWithdraw;
            wdNote = isFlatAccount ? "[PROFIT W/D: READY]" : "[PROFIT W/D: WAIT]";
            wdColor = isFlatAccount ? clrLime : clrGold;
           }

   string withdrawStr = "";
   if(recWithdraw > 0.0)
      withdrawStr = StringFormat("REC. WITHDRAW: $%.2f (Max: $%.2f) %s", recWithdraw, maxSafeWithdraw, wdNote);
   else
      withdrawStr = StringFormat("REC. WITHDRAW: $0.00 (Keep $%.0f Buffer) %s", safeWorkingBuffer, wdNote);

   CreateDashboardLabel(DASH_PREFIX+"WITHDRAW", withdrawStr, tx, y+94, 8, wdColor);

   string tgtEqStr = StringFormat("TARGET EQ   : $%.2f (Hits: %d) | Day: %s$%.2f (%s%.1f%%)", gbltargetEquity, gbltargetEquityCounter, (dayPL >= 0 ? "+" : "-"), MathAbs(dayPL), (dayPL >= 0 ? "+" : ""), dayPLPct);
   color tgtClr = (gbltargetEquityCounter > 0 || dayPL >= 0) ? clrLime : clrTomato;
   CreateDashboardLabel(DASH_PREFIX+"TGTEQ", tgtEqStr, tx, y+110, 8, tgtClr);

   string cycleStr = StringFormat("CYCLE / LOCK: %s$%.2f / Next: $%.2f | Lock: $%.2f", (totalCycleProfit >= 0 ? "+" : "-"), MathAbs(totalCycleProfit), emaNextTarget, emaLockedPrf);
   CreateDashboardLabel(DASH_PREFIX+"LAD_CYCLE", cycleStr, tx, y+126, 8, (totalCycleProfit >= 0 ? clrLime : clrTomato));

// ==========================================================
// SECTION 2: BASKETS & FLOATING P/L
// ==========================================================
   CreateDashboardPanel(DASH_PREFIX+"SEC_BSK", x, y+146, w, 18, C'28,38,50');
   CreateDashboardLabel(DASH_PREFIX+"BSK_H", "--- BASKETS & FLOATING P/L ($2x TARGET + TRAIL) ---", tx, y+148, 8, clrAqua);

   double targetProfit = GetDynamicBasketProfitTarget() * (balancelomultipler > 0 ? balancelomultipler : 1);

   string buyStatus = (regBuyPL >= targetProfit && regBuyOrders > 0) ? "[READY TO CLOSE]" : StringFormat("[Tgt: >$%.2f]", targetProfit);
   color buyClr = (regBuyPL >= targetProfit && regBuyOrders > 0) ? clrLime : (regBuyPL > 0 ? clrDeepSkyBlue : (regBuyOrders > 0 ? clrTomato : clrSilver));
   string buyBskStr = StringFormat("BUY BASKET  : (%d | %.2fL) %s$%.2f  %s", regBuyOrders, regBuyLots, (regBuyPL >= 0 ? "+" : "-"), MathAbs(regBuyPL), buyStatus);
   CreateDashboardLabel(DASH_PREFIX+"BSK_BUY", buyBskStr, tx, y+166, 8, buyClr);

   string sellStatus = (regSellPL >= targetProfit && regSellOrders > 0) ? "[READY TO CLOSE]" : StringFormat("[Tgt: >$%.2f]", targetProfit);
   color sellClr = (regSellPL >= targetProfit && regSellOrders > 0) ? clrLime : (regSellPL > 0 ? clrDeepSkyBlue : (regSellOrders > 0 ? clrTomato : clrSilver));
   string sellBskStr = StringFormat("SELL BASKET : (%d | %.2fL) %s$%.2f  %s", regSellOrders, regSellLots, (regSellPL >= 0 ? "+" : "-"), MathAbs(regSellPL), sellStatus);
   CreateDashboardLabel(DASH_PREFIX+"BSK_SELL", sellBskStr, tx, y+182, 8, sellClr);

   double netPL = regBuyPL + regSellPL;
   double totLots = regBuyLots + regSellLots + recLots;
   string netStr = StringFormat("NET FLOAT   : %s$%.2f | Orders: %d/%d (Lots: %.2fL)", (netPL >= 0 ? "+" : "-"), MathAbs(netPL), totalOrders, MaxOpenOrders, totLots);
   CreateDashboardLabel(DASH_PREFIX+"FLOAT", netStr, tx, y+198, 8, (netPL >= 0 ? clrLime : clrTomato));

// ==========================================================
// SECTION 3: TREND & SIGNALS (Merged & High-Density)
// ==========================================================
   CreateDashboardPanel(DASH_PREFIX+"SEC_SIG", x, y+218, w, 18, C'28,38,50');
   CreateDashboardLabel(DASH_PREFIX+"SIG_H", "--- TREND & SIGNALS ---", tx, y+220, 8, clrAqua);

// 1. Trend & SSL Direction + Strength + Angle
   string emaShortDir = (EMADirection == 1) ? "BULL (+1)" : (EMADirection == -1 ? "BEAR (-1)" : "FLAT (0)");
   bool isEmaWeak = IsEmaWEAKDistanceReduced50PercentFromPeak();
   string emaStrength = isEmaWeak ? "WEAK" : "STRONG";
   string spikeTag = (EMADirection == 1 && GlobalEmaAngle30 < 0.0) ? ", SPIKE BULL" : ((EMADirection == -1 && GlobalEmaAngle30 > 0.0) ? ", SPIKE BEAR" : "");
   if(InpEnableSpikeProfitLadder)
     {
      double mult = (InpSpikeLadderUseMultiplier && balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
      double minToProtect = InpSpikeMinProfitToProtectUSD * mult;
      if(g_spikeBuyBucketPeakPL >= minToProtect)
         spikeTag += StringFormat(" [LAD: B Pk=$%.1f Flr=$%.1f]", g_spikeBuyBucketPeakPL, g_spikeBuyBucketPeakPL * (InpSpikeLadderProtectPct / 100.0));
      if(g_spikeSellBucketPeakPL >= minToProtect)
         spikeTag += StringFormat(" [LAD: S Pk=$%.1f Flr=$%.1f]", g_spikeSellBucketPeakPL, g_spikeSellBucketPeakPL * (InpSpikeLadderProtectPct / 100.0));
     }
   string sslShortDir = (currentSSLDirection > 0) ? "BUY (+1)" : (currentSSLDirection < 0 ? "SELL (-1)" : "NONE");
   if(InpFollowEmaIgnoreSsl && ((EMADirection == 1 && currentSSLDirection < 0) || (EMADirection == -1 && currentSSLDirection > 0)))
      sslShortDir += " (IGNORED)";
   color trendColor = (EMADirection == 1) ? clrLime : (EMADirection == -1 ? clrTomato : clrGold);
   string trendStr = StringFormat("TREND & SSL : EMA: %s [%s, %+.1f deg%s] | SSL: %s", emaShortDir, emaStrength, GlobalEmaAngle30, spikeTag, sslShortDir);
   CreateDashboardLabel(DASH_PREFIX+"TREND", trendStr, tx, y+238, 8, trendColor);

// 2. EMA Distances: Live, Current Peak, Previous Peak
   if(g_prevEmaHighestDistance <= 0.0)
     {
      InitializePreviousEmaCycleValues();
     }

   double currHighestDist = 0.0;
   if(EMADirection == 1)
      currHighestDist = GetHighestEmaDistanceSinceEmaFlip();
   else
      if(EMADirection == -1)
         currHighestDist = GetLowestEmaDistanceSinceEmaFlip();
      else
         currHighestDist = MathMax(GetHighestEmaDistanceSinceEmaFlip(), GetLowestEmaDistanceSinceEmaFlip());

   double liveEmaVal = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   double liveEmaDist = (liveEmaVal > 0.0) ? MathAbs(Bid - liveEmaVal) : 0.0;

   double mult4X = (InpEmaFlipWideBreathingMultiplier > 0.0) ? InpEmaFlipWideBreathingMultiplier : 4.0;
   double extraSafe = (InpEmaFlipWideBreathingSafeExtraRaw > 0.0) ? InpEmaFlipWideBreathingSafeExtraRaw : 100.0;
   double minFloor = (InpEmaFlipWideBreathingMinFloorRaw > 0.0) ? InpEmaFlipWideBreathingMinFloorRaw : 1000.0;
   double currBuffer4X = MathMax(minFloor, (currHighestDist * mult4X) + extraSafe);

   g_currentEmaHighestDistance = currHighestDist;
   g_currentEma4XBuffer        = currBuffer4X;
   g_currentEmaPeakPrice       = (EMADirection == 1 ? GetHighestPriceSinceEmaFlip() : GetLowestPriceSinceEmaFlip());

   string emaDistStr = StringFormat("EMA DISTANCE: Live: $%.1f | Peak: $%.1f | Prev: $%.1f", liveEmaDist, currHighestDist, g_prevEmaHighestDistance);
   CreateDashboardLabel(DASH_PREFIX+"EMA_DIST", emaDistStr, tx, y+254, 8, clrWhite);

// 3. LSD Sweep Summary
   bool hasRedLine = IsLsdSweepRedLinePresent();
   bool hasGreenLine = IsLsdSweepGreenLinePresent();
   string lsdSigName = (g_rememberedSweepSignal != "" ? g_rememberedSweepSignal : (g_lastSweepType != "" ? g_lastSweepType : "NONE"));
   color lsdClr = (lsdSigName == "SSLS") ? clrLime : (lsdSigName == "BSLS" ? clrTomato : clrSilver);
   string lineDesc = hasRedLine ? "RED (EQH-R)" : (hasGreenLine ? "GREEN (EQH-G)" : "Scanning");
   int actSweep = GetActiveLsdSweepSignalForGap();
   string gapAdvice = "1X";
   if(actSweep == -1)
      gapAdvice = "BUY 2X Guard";
   else
      if(actSweep == 1)
         gapAdvice = "SELL 2X Guard";
   string lsdSummary = StringFormat("LSD SWEEP   : %s | Line: %s | %s", lsdSigName, lineDesc, gapAdvice);
   CreateDashboardLabel(DASH_PREFIX+"SWEEP", lsdSummary, tx, y+270, 8, lsdClr);

// ==========================================================
// SECTION 4: SPECIAL ORDERS & RISK (Dynamic & Clean)
// ==========================================================
   CreateDashboardPanel(DASH_PREFIX+"SEC_RSK", x, y+290, w, 18, C'28,38,50');
   CreateDashboardLabel(DASH_PREFIX+"RSK_H", "--- SPECIAL ORDERS & RISK ---", tx, y+292, 8, clrAqua);

// Dynamic Special Orders: Pending / Recovery / Flip Support
   string spcSummary = "";
   color spcColor = clrSilver;
   if(recCount > 0)
     {
      spcSummary = StringFormat("RECOVERY #%d (%s %.2fL) %s$%.2f", recTicket, (recType == OP_BUY ? "BUY" : "SELL"), recLots, (recPL >= 0 ? "+" : "-"), MathAbs(recPL));
      spcColor = (recPL >= 0 ? clrLime : clrTomato);
     }
   else
      if(flipCount > 0)
        {
         spcSummary = StringFormat("FLIP SUPPORT #%d (%.2fL) %s$%.2f", flipTicket, flipLots, (flipPL >= 0 ? "+" : "-"), MathAbs(flipPL));
         spcColor = (flipPL >= 0 ? clrLime : clrGold);
        }
      else
         if(pendingBuyCount > 0 && pendingSellCount > 0)
           {
            double actBGap = GetSSLLongShortPendingGapRaw(OP_BUY, false);
            double actSGap = GetSSLLongShortPendingGapRaw(OP_SELL, false);
            spcSummary = StringFormat("BUY ($%.0f) & SELL ($%.0f) STOPS Active", actBGap, actSGap);
            spcColor = clrGold;
           }
         else
            if(pendingBuyCount > 0)
              {
               double actBGap = GetSSLLongShortPendingGapRaw(OP_BUY, false);
               spcSummary = StringFormat("BUY STOP @ %." + IntegerToString(Digits) + "f ($%.0f Gap%s)", pendingBuyPrice, actBGap, (actBGap > SSLLongShortPendingGapRaw ? " [2X]" : ""));
               spcColor = clrDeepSkyBlue;
              }
            else
               if(pendingSellCount > 0)
                 {
                  double actSGap = GetSSLLongShortPendingGapRaw(OP_SELL, false);
                  spcSummary = StringFormat("SELL STOP @ %." + IntegerToString(Digits) + "f ($%.0f Gap%s)", pendingSellPrice, actSGap, (actSGap > SSLLongShortPendingGapRaw ? " [2X]" : ""));
                  spcColor = clrTomato;
                 }
               else
                 {
                  spcSummary = "NONE (Market Active)";
                  spcColor = clrSilver;
                 }
   CreateDashboardLabel(DASH_PREFIX+"SPECIAL_ORD", "SPECIAL ORDS: " + spcSummary, tx, y+310, 8, spcColor);

// Day Risk Line
   int    drDecayH = 0;
   double drDecayUSD = 0.0;
   double drOpenBase = (g_dayOpeningBalance > 0.0) ? g_dayOpeningBalance : AccountBalance();
   double drEffTgt   = GetEffectiveDailyTargetEquity(drDecayH, drDecayUSD);
   double drPkProfit = (g_dailyEquityPeakEquity > drOpenBase) ? (g_dailyEquityPeakEquity - drOpenBase) : MathMax(0.0, drEffTgt - drOpenBase);
   double drFlrPct   = GetDailyEquityRetraceFloorPct(drPkProfit);
   string drFlrTag   = FormatDayEquityRetraceFloorBadge(drOpenBase, drPkProfit, drFlrPct);
   int    initProtCnt   = GetInitProtectedOrderCount();
   string dayRiskStatus = g_dailyEquityTradingBlocked ? "PAUSED" : (g_dayProfitPausedBySpike ? "SPIKE PAUSE" : (g_dayProfitSpikeBypassedByOppLoss ? "OPP-LOSS FOCUS" : "OK"));
   if(initProtCnt > 0)
      dayRiskStatus = dayRiskStatus + StringFormat("|PROT:%d", initProtCnt);
   color  dayRiskClr    = (g_dayProfitPausedBySpike || g_dayProfitSpikeBypassedByOppLoss) ? clrGold : (HasBasketNewOrderLossLimit() ? clrTomato : clrLime);
   string dayRiskStr    = StringFormat("DAY RISK    : Tgt +$%.0f | %s | MaxLoss -$%.0f | Room $%.2f [%s]",
                                       DailyEquityStopUSD * GetDailyEquityAmountMultiplier(), drFlrTag, DailyEquityMaxLossUSD * balancelomultipler,
                                       riskRemaining, dayRiskStatus);
   CreateDashboardLabel(DASH_PREFIX+"DAY_RISK", dayRiskStr, tx, y+326, 8, dayRiskClr);

// ==========================================================
// SECTION 5: OVERNIGHT STAIRCASE — BUY & SELL PLAIN SUMMARY
// ==========================================================
   bool   stEnabled = InpEnableOvernightStaircaseGuard;
   bool   stInWin   = (stEnabled && IsOvernightStaircaseWindowGST());
   bool   stSpkOff  = (stEnabled && IsStaircasePausedByActiveSpike());
   bool   stAnyBlk  = (stInWin && !stSpkOff && (g_stairLowSellBlocked || g_stairHighBuyBlocked));
   color  stHdrClr  = (!stEnabled || !stInWin) ? clrGainsboro : (stSpkOff ? clrOrange : (stAnyBlk ? clrRed : clrLime));
   string stState   = !stEnabled ? "OFF" : (stSpkOff ? "SPIKE OFF" : (stAnyBlk ? "BLOCKED" : (stInWin ? "ACTIVE" : "INACTIVE")));
   string stHdrTxt  = StringFormat("--- STAIRCASE %02d:00-%02d:00 GST [%s] ---",
                                   InpStaircaseStartHourGST, InpStaircaseEndHourGST, stState);
   CreateDashboardPanel(DASH_PREFIX+"SEC_BLK", x, y+346, w, 18, C'28,38,50');
   CreateDashboardLabel(DASH_PREFIX+"BLK_H", stHdrTxt, tx, y+348, 8, stHdrClr);

   string stRows[10];
   color  stClrs[10];
   string stTips[10];
   for(int clrIdx = 0; clrIdx < 10; clrIdx++)
     {
      stRows[clrIdx] = "";
      stClrs[clrIdx] = clrGainsboro;
      stTips[clrIdx] = "";
     }

   int    minLotN    = MathMax(1, InpStaircaseLotCapMinLevels);
   bool   buyCapOn   = (stInWin && InpStaircaseMaxLotFromN2 > 0.0 && g_stairHighCount >= minLotN);
   bool   sellCapOn  = (stInWin && InpStaircaseMaxLotFromN2 > 0.0 && g_stairLowCount >= minLotN);
   bool   buyGap2x   = (stInWin && InpStaircaseGapMultFromN2 > 1.0 && g_stairLowCount >= minLotN);
   bool   sellGap2x  = (stInWin && InpStaircaseGapMultFromN2 > 1.0 && g_stairHighCount >= minLotN);
   string buyCapTag  = (buyCapOn && buyGap2x) ? " [0.01|2xG]" : (buyCapOn ? StringFormat(" [%.2fL]", InpStaircaseMaxLotFromN2) : (buyGap2x ? " [2xG]" : ""));
   string sellCapTag = (sellCapOn && sellGap2x) ? " [0.01|2xG]" : (sellCapOn ? StringFormat(" [%.2fL]", InpStaircaseMaxLotFromN2) : (sellGap2x ? " [2xG]" : ""));

   // ---- BUY (2 rows: Status + Why / Steps) ----
   string buyLine1 = "", buyLine2 = "";
   color  buyClr1  = clrGainsboro, buyClr2 = clrGainsboro;
   if(!stEnabled)
     {
      buyLine1 = "BUY  : NORMAL (Staircase disabled)";
      buyLine2 = "  Why: Filter turned off in settings";
     }
   else if(!stInWin)
     {
      buyLine1 = "BUY  : NORMAL (Off-hours)";
      buyLine2 = StringFormat("  Why: Active only %02d:00-%02d:00 GST | Hits: %d",
                              InpStaircaseStartHourGST, InpStaircaseEndHourGST, g_stairBuyBlockHits);
     }
   else if(g_stairHighBuyBlocked)
     {
      buyClr1  = clrRed;
      buyClr2  = clrRed;
      buyLine1 = StringFormat("BUY  : BLOCKED | Reversed 2 steps (%d up)%s", g_stairHighCount, buyCapTag);
      buyLine2 = StringFormat("  Why: %s | Hits: %d", (g_stairHighReason != "" ? g_stairHighReason : "Dropped past 2nd step"), g_stairBuyBlockHits);
     }
   else if(g_stairHighArmed)
     {
      buyClr1  = clrGold;
      buyClr2  = clrGold;
      buyLine1 = StringFormat("BUY  : WATCH | Past 1 step (%d up)%s", g_stairHighCount, buyCapTag);
      buyLine2 = InpStaircaseEnableN2BlockAndSLLock
                 ? StringFormat("  Why: 1 more step down blocks BUY | Hits: %d", g_stairBuyBlockHits)
                 : "  Why: Block/SL lock OFF (0.01L & 2xG only)";
     }
   else if(g_stairHighCount < InpStaircaseMinLevels)
     {
      buyClr1  = clrLime;
      buyClr2  = clrGainsboro;
      int needH = InpStaircaseMinLevels - g_stairHighCount;
      buyLine1 = StringFormat("BUY  : ALLOWED | %d/%d up steps%s", g_stairHighCount, InpStaircaseMinLevels, buyCapTag);
      buyLine2 = StringFormat("  Why: %s | Need %d more step(s)", (g_stairHighReason != "" ? g_stairHighReason : "Building up steps"), needH);
     }
   else
     {
      buyClr1  = clrLime;
      buyClr2  = clrLime;
      buyLine1 = StringFormat("BUY  : ALLOWED | %d up steps (Safe)%s", g_stairHighCount, buyCapTag);
      buyLine2 = StringFormat("  Why: %s | Hits: %d", (g_stairHighReason != "" ? g_stairHighReason : "No pullback past step 1"), g_stairBuyBlockHits);
     }

   stRows[0] = buyLine1; stClrs[0] = buyClr1;
   stRows[1] = buyLine2; stClrs[1] = buyClr2;
   stTips[0] = StringFormat("BUY Guard | Steps=%d/%d | MaxLot=%s | GapMult=%.1fx | Armed=%s | Blocked=%s | BlockedHits=%d | Block exempt: SPIKE & 30MIN",
                            g_stairHighCount, InpStaircaseMinLevels,
                            (buyCapOn ? DoubleToString(InpStaircaseMaxLotFromN2, 2) + "L" : "Normal"),
                            (buyGap2x ? InpStaircaseGapMultFromN2 : 1.0),
                            (g_stairHighArmed ? "YES" : "NO"),
                            (g_stairHighBuyBlocked ? "YES" : "NO"), g_stairBuyBlockHits);
   stTips[1] = stTips[0];

   // ---- SELL (2 rows: Status + Why / Steps) ----
   string sellLine1 = "", sellLine2 = "";
   color  sellClr1  = clrGainsboro, sellClr2 = clrGainsboro;
   if(!stEnabled)
     {
      sellLine1 = "SELL : NORMAL (Staircase disabled)";
      sellLine2 = "  Why: Filter turned off in settings";
     }
   else if(!stInWin)
     {
      sellLine1 = "SELL : NORMAL (Off-hours)";
      sellLine2 = StringFormat("  Why: Active only %02d:00-%02d:00 GST | Hits: %d",
                               InpStaircaseStartHourGST, InpStaircaseEndHourGST, g_stairSellBlockHits);
     }
   else if(g_stairLowSellBlocked)
     {
      sellClr1  = clrRed;
      sellClr2  = clrRed;
      sellLine1 = StringFormat("SELL : BLOCKED | Reversed 2 steps (%d dn)%s", g_stairLowCount, sellCapTag);
      sellLine2 = StringFormat("  Why: %s | Hits: %d", (g_stairLowReason != "" ? g_stairLowReason : "Bounced past 2nd step"), g_stairSellBlockHits);
     }
   else if(g_stairLowArmed)
     {
      sellClr1  = clrGold;
      sellClr2  = clrGold;
      sellLine1 = StringFormat("SELL : WATCH | Past 1 step (%d dn)%s", g_stairLowCount, sellCapTag);
      sellLine2 = InpStaircaseEnableN2BlockAndSLLock
                  ? StringFormat("  Why: 1 more step up blocks SELL | Hits: %d", g_stairSellBlockHits)
                  : "  Why: Block/SL lock OFF (0.01L & 2xG only)";
     }
   else if(g_stairLowCount < InpStaircaseMinLevels)
     {
      sellClr1  = clrLime;
      sellClr2  = clrGainsboro;
      int needL = InpStaircaseMinLevels - g_stairLowCount;
      sellLine1 = StringFormat("SELL : ALLOWED | %d/%d down steps%s", g_stairLowCount, InpStaircaseMinLevels, sellCapTag);
      sellLine2 = StringFormat("  Why: %s | Need %d more step(s)", (g_stairLowReason != "" ? g_stairLowReason : "Building down steps"), needL);
     }
   else
     {
      sellClr1  = clrLime;
      sellClr2  = clrLime;
      sellLine1 = StringFormat("SELL : ALLOWED | %d down steps (Safe)%s", g_stairLowCount, sellCapTag);
      sellLine2 = StringFormat("  Why: %s | Hits: %d", (g_stairLowReason != "" ? g_stairLowReason : "No bounce past step 1"), g_stairSellBlockHits);
     }

   stRows[2] = sellLine1; stClrs[2] = sellClr1;
   stRows[3] = sellLine2; stClrs[3] = sellClr2;
   stTips[2] = StringFormat("SELL Guard | Steps=%d/%d | MaxLot=%s | GapMult=%.1fx | Armed=%s | Blocked=%s | BlockedHits=%d | Block exempt: SPIKE & 30MIN",
                            g_stairLowCount, InpStaircaseMinLevels,
                            (sellCapOn ? DoubleToString(InpStaircaseMaxLotFromN2, 2) + "L" : "Normal"),
                            (sellGap2x ? InpStaircaseGapMultFromN2 : 1.0),
                            (g_stairLowArmed ? "YES" : "NO"),
                            (g_stairLowSellBlocked ? "YES" : "NO"), g_stairSellBlockHits);
   stTips[3] = stTips[2];

   // Compact footer note on row 4 (LIVE 8032-8037: W1/W2/W3 sideways ladder + H-line RELAX/TGT + 1-per-step counts)
   string hlNote = "";
   color  hlClr  = clrGainsboro;
   string ordTag = InpStaircaseEnableOrders
                   ? StringFormat("O:B%d/S%d", g_stairHighOrdersOpened, g_stairLowOrdersOpened)
                   : "O:OFF";
   int maxWarn = MathMax(g_stairHighWarnStage, g_stairLowWarnStage);
   if(stSpkOff)
     {
      hlNote = StringFormat("PAUSED: Spike active | %s", ordTag);
      hlClr  = clrOrange;
     }
   else if(stInWin && InpStaircaseEnableRevLossClose && maxWarn >= 1)
     {
      bool hiDom   = (g_stairHighWarnStage >= g_stairLowWarnStage);
      int  wStg    = hiDom ? g_stairHighWarnStage    : g_stairLowWarnStage;
      int  wMin    = hiDom ? g_stairHighWarnStallMin : g_stairLowWarnStallMin;
      int  wMods   = hiDom ? g_stairHighWarn2ModCount : g_stairLowWarn2ModCount;
      string wSide = hiDom ? "BUY" : "SELL";
      if(wStg == 1)      { hlNote = StringFormat("W1:%s WATCH %dm | %s", wSide, wMin, ordTag); hlClr = clrGold; }
      else if(wStg == 2) { hlNote = StringFormat("W2:%s SL(%d) %dm | %s", wSide, wMods, wMin, ordTag); hlClr = clrDarkOrange; }
      else               { hlNote = StringFormat("W3:%s CLS(%d) %dm | %s", wSide, g_stairRevLossClosedCount, wMin, ordTag); hlClr = clrOrangeRed; }
     }
   else if(stInWin && InpStaircaseUseHLineRelaxZone)
     {
      int dFlow = GetStaircaseFlowDirection(InpPriorSrStaircaseMinSteps);
      string rlTagD = ""; double rlLvlD = 0.0;
      if(dFlow != 0 && IsStaircaseRelaxingAtHLine((dFlow == 1), rlTagD, rlLvlD))
        {
         bool strongSt = (InpPriorSrStrongStairDisableP1P2 && IsStrongSameDirStaircase((dFlow == 1), InpPriorSrStrongStairMinSteps));
         hlNote = StringFormat("RLX %s %.0f (%s) | %s", rlTagD, rlLvlD, (strongSt ? "P1/P2 OFF" : "P1/P2"), ordTag);
         hlClr  = clrGold;
        }
      else if(dFlow != 0 && GetStaircaseRevisitTargetHLine(dFlow, rlTagD, rlLvlD))
        {
         hlNote = StringFormat("AIR %s TGT %s %.0f | %s", (dFlow == -1 ? "DN" : "UP"), rlTagD, rlLvlD, ordTag);
         hlClr  = clrAqua;
        }
     }
   stRows[4] = (hlNote != "")
               ? ((stSpkOff || (maxWarn >= 1 && InpStaircaseEnableRevLossClose)) ? hlNote : StringFormat("HL:%s", hlNote))
               : StringFormat("INFO:$%.0f N>=%d %.2fL %.0fxG | %s | SL:%s",
                              InpStaircaseMinStepGapRaw, minLotN, InpStaircaseMaxLotFromN2, InpStaircaseGapMultFromN2,
                              ordTag, (InpStaircaseEnableN2BlockAndSLLock ? "ON" : "OFF"));
   stClrs[4] = hlClr;
   stTips[4] = StringFormat("Step gap $%.0f raw | Mode=%s (1/step, %.2fL, N>=%d, Dist=$%.0f-$%.0f): H=%d [%s] L=%d [%s] | W1/W2/W3 (%d/%d/%dm, SL=$%.0f/$%.0f): UP=W%d(%dm,m%d) DN=W%d(%dm,m%d) | W3<%.0f%%: %d cls ($%.2f) [%s]",
                            InpStaircaseMinStepGapRaw, (InpStaircaseOrderMode == 1 ? "REV_HOME(B)" : "FOLLOW"),
                            InpStaircaseOrderLotSize, InpStaircaseOrderMinSteps,
                            InpStaircaseRevHomeMinDistRaw, InpStaircaseRevHomeMaxDistRaw,
                            g_stairHighOrdersOpened, g_stairHighOrderStatus,
                            g_stairLowOrdersOpened, g_stairLowOrderStatus,
                            InpStairWarn1SidewaysMin, InpStairWarn2SidewaysMin, InpStairWarn3SidewaysMin,
                            InpStairWarn2SafetySLRaw, InpStairWarn2ProfitSLRaw,
                            g_stairHighWarnStage, g_stairHighWarnStallMin, g_stairHighWarn2ModCount,
                            g_stairLowWarnStage, g_stairLowWarnStallMin, g_stairLowWarn2ModCount,
                            InpStaircaseRevLossProfitPct * 100.0, g_stairRevLossClosedCount, g_stairRevLossSpentTodayUSD, g_stairRevLossStatus);

   int showBlk = MathMin(5, g_orderBlockHistCount);
   stRows[5] = StringFormat("--- LAST BLOCKED ORDERS (%d/%d) ---", showBlk, g_orderBlockHistCount);
   stClrs[5] = clrSkyBlue;
   stTips[5] = "Latest 5 distinct reasons why a new order was blocked (gate + method + hits + live detail).";

   for(int si = 0; si < 6; si++)
     {
      string lblName = DASH_PREFIX + "BLK_ROW_" + IntegerToString(si);
      int    rowY    = y + 366 + (si * 16);
      string txt     = stRows[si];
      if(StringLen(txt) > 58)
         txt = StringSubstr(txt, 0, 56) + "..";
      CreateDashboardLabel(lblName, txt, tx, rowY, 8, stClrs[si]);
      ObjectSetString(0, lblName, OBJPROP_TOOLTIP, stTips[si]);
     }
   for(int oldSi = 6; oldSi < 10; oldSi++)
      ObjectDelete(0, DASH_PREFIX + "BLK_ROW_" + IntegerToString(oldSi));

   int maxHdrChars = MathMax(58, (int)((w - 24) / 5.9));
   int maxDtlChars = MathMax(66, (int)((w - 24) / 5.2));
   for(int bi = 0; bi < 5; bi++)
     {
      string hLbl = DASH_PREFIX + "BLK_DET_H_" + IntegerToString(bi);
      string dLbl = DASH_PREFIX + "BLK_DET_D_" + IntegerToString(bi);
      int    hy   = y + 464 + (bi * 28);
      int    dy   = y + 477 + (bi * 28);

      if(bi >= showBlk)
        {
         if(showBlk == 0 && bi == 0)
           {
            CreateDashboardLabel(hLbl, "  (No blocked orders yet this session)", tx, hy, 8, clrGainsboro);
            ObjectSetString(0, hLbl, OBJPROP_TOOLTIP, "No order-creation blocks have been recorded yet.");
            ObjectDelete(0, dLbl);
           }
         else
           {
            ObjectDelete(0, hLbl);
            ObjectDelete(0, dLbl);
           }
         continue;
        }

      int    bType = g_orderBlockHistType[bi];
      bool   isB   = (bType == OP_BUY  || bType == OP_BUYSTOP  || bType == OP_BUYLIMIT);
      bool   isS   = (bType == OP_SELL || bType == OP_SELLSTOP || bType == OP_SELLLIMIT);
      string sideS = isB ? "BUY" : (isS ? "SELL" : "?");
      color  bClr  = isB ? clrDeepSkyBlue : (isS ? clrGold : clrSilver);

      string tStr = (g_orderBlockHistTime[bi] > 0)
                    ? TimeToString(g_orderBlockHistTime[bi] + (ServerToDubaiOffsetHours * 3600), TIME_MINUTES)
                    : "--:--";
      string gate = g_orderBlockHistHeadline[bi];
      int pipePos = StringFind(gate, " | ", 0);
      if(pipePos >= 0)
         gate = StringSubstr(gate, pipePos + 3);
      string mTag = g_orderBlockHistMethod[bi];
      if(StringLen(mTag) > 18)
         mTag = StringSubstr(mTag, 0, 17) + ".";
      string hitsTag = (g_orderBlockHistHits[bi] > 1) ? StringFormat(" x%d", g_orderBlockHistHits[bi]) : "";
      string hdrTxt = (mTag != "")
                      ? StringFormat("%s %s [%s] %s%s", tStr, sideS, mTag, gate, hitsTag)
                      : StringFormat("%s %s %s%s", tStr, sideS, gate, hitsTag);
      if(StringLen(hdrTxt) > maxHdrChars)
         hdrTxt = StringSubstr(hdrTxt, 0, maxHdrChars - 2) + "..";

      string dtlRaw = g_orderBlockHistDetail[bi];
      StringReplace(dtlRaw, "\r", " ");
      StringReplace(dtlRaw, "\n", " ");
      string dtlTxt = (dtlRaw != "") ? ("  -> " + dtlRaw) : ("  -> " + g_orderBlockHistHeadline[bi]);
      if(StringLen(dtlTxt) > maxDtlChars)
         dtlTxt = StringSubstr(dtlTxt, 0, maxDtlChars - 2) + "..";

      string fullTip = StringFormat("%s | %s%s | Hits=%d\n%s",
                                    tStr,
                                    g_orderBlockHistHeadline[bi],
                                    (g_orderBlockHistMethod[bi] != "" ? " [" + g_orderBlockHistMethod[bi] + "]" : ""),
                                    g_orderBlockHistHits[bi],
                                    g_orderBlockHistDetail[bi]);
      CreateDashboardLabel(hLbl, hdrTxt, tx, hy, 8, bClr);
      ObjectSetString(0, hLbl, OBJPROP_TOOLTIP, fullTip);
      CreateDashboardLabel(dLbl, dtlTxt, tx, dy, 7, C'195,210,225');
      ObjectSetString(0, dLbl, OBJPROP_TOOLTIP, fullTip);
     }

// ==========================================================
// SECTION 6: DAILY LOGS & ERROR TRACKER (DEMO / LIVE / TESTER)
// ==========================================================
   EnsureDailyLogFilesReady(false);
   string dashEnvMode = GetLoggerEnvMode();
   color  dashEnvClr  = (dashEnvMode == "LIVE") ? clrLime : ((dashEnvMode == "DEMO") ? clrAqua : clrGold);
   CreateDashboardPanel(DASH_PREFIX+"SEC_LOG", x, y+610, w, 18, C'28,38,50');
   string dashLogHdr = StringFormat("--- DAILY LOGS [%s | Acc #%s | EA_Logs\\%s] ---", dashEnvMode, GetLoggerAccountIdStr(), dashEnvMode);
   CreateDashboardLabel(DASH_PREFIX+"LOG_H", dashLogHdr, tx, y+612, 8, dashEnvClr);

   string dashErrLogFile = "LOG FILE  : " + GetActiveErrorLogDisplayName();
   CreateDashboardLabel(DASH_PREFIX+"LOG_FILE", dashErrLogFile, tx, y+630, 8, dashEnvClr);

   string dashCsvLogFile = "ORDER CSV : " + GetActiveOrderCsvDisplayName();
   CreateDashboardLabel(DASH_PREFIX+"CSV_FILE", dashCsvLogFile, tx, y+646, 8, clrWhite);

   string dashErrTrack = "";
   color  dashErrClr   = clrLime;
   if(!InpEnableOrderLogger)
     {
      dashErrTrack = "ERRORS    : LOGGER DISABLED";
      dashErrClr   = clrSilver;
     }
   else
      if(g_dailyErrorCount == 0)
        {
         dashErrTrack = StringFormat("ERRORS    : Today: 0 Errors | %s [CLEAN]", GetLoggerDateStamp());
         dashErrClr   = clrLime;
        }
      else
        {
         string shortOp = g_lastLoggedErrorOp;
         if(StringLen(shortOp) > 15)
            shortOp = StringSubstr(shortOp, 0, 15);
         string errClock = (g_lastLoggedErrorTime > 0)
                           ? StringFormat("%02d:%02d", TimeHour(g_lastLoggedErrorTime), TimeMinute(g_lastLoggedErrorTime))
                           : "--:--";
         dashErrTrack = StringFormat("ERRORS    : Today:%d | Last:#%d %s @%s",
                                     g_dailyErrorCount, g_lastLoggedErrorCode, shortOp, errClock);
         dashErrClr   = clrTomato;
        }
   CreateDashboardLabel(DASH_PREFIX+"LOG_ERR", dashErrTrack, tx, y+662, 8, dashErrClr);

// LIVE 1035: Latest Server Slippage Row (requested price vs actual fill price)
   string dashSlipTxt = "";
   color  dashSlipClr = clrSilver;
   string dashSlipTip = "Real server slippage (negative = worse fill than requested/SL/TP). Log: " + GetActiveSlippageCsvDisplayName();
   if(g_slipCount <= 0)
     {
      dashSlipTxt = "SLIPPAGE  : No fills yet (Srv req vs fill)";
     }
   else
     {
      double avg20 = GetSlippageAvgRecentRaw();
      dashSlipTxt = StringFormat("SLIPPAGE  : %s$%.1fr (%s) | Avg20:%s$%.1fr | W:%d/%d",
                                 (g_slipLastRaw >= 0.0 ? "+" : "-"), MathAbs(g_slipLastRaw), g_slipLastKind,
                                 (avg20 >= 0.0 ? "+" : "-"), MathAbs(avg20), g_slipNegCount, g_slipCount);
      dashSlipClr = (avg20 >= -1.0 ? clrLime : (avg20 >= -5.0 ? clrGold : clrTomato));
      dashSlipTip = StringFormat("Last: #%d %s %s %.2fL req=%s fill=%s slip=%s$%.2fr (%s$%.2f) | Total=%s$%.2f (%d fills, %d worse) | Worst: #%d %s %s$%.2fr (%s$%.2f) | File: %s",
                                 g_slipLastTicket, g_slipLastDir, g_slipLastKind, g_slipLastLots,
                                 DoubleToString(g_slipLastReqPx, Digits), DoubleToString(g_slipLastFillPx, Digits),
                                 (g_slipLastRaw >= 0.0 ? "+" : "-"), MathAbs(g_slipLastRaw),
                                 (g_slipLastUSD >= 0.0 ? "+" : "-"), MathAbs(g_slipLastUSD),
                                 (g_slipSumUSD >= 0.0 ? "+" : "-"), MathAbs(g_slipSumUSD), g_slipCount, g_slipNegCount,
                                 g_slipWorstTicket, g_slipWorstKind,
                                 (g_slipWorstRaw >= 0.0 ? "+" : "-"), MathAbs(g_slipWorstRaw),
                                 (g_slipWorstUSD >= 0.0 ? "+" : "-"), MathAbs(g_slipWorstUSD),
                                 GetActiveSlippageCsvDisplayName());
     }
   CreateDashboardLabel(DASH_PREFIX+"SLIP_SRV", dashSlipTxt, tx, y+678, 8, dashSlipClr);
   ObjectSetString(0, DASH_PREFIX+"SLIP_SRV", OBJPROP_TOOLTIP, dashSlipTip);

// ==========================================================
// RESUME TRADING BUTTON (Manual unpause on chart click)
// ==========================================================
   string btnName = DASH_PREFIX + "BTN_RESUME_DAY";
   bool   isStopped   = (DayProfitLadderTradingStopped || g_dailyEquityAdverseLossHitToday || !EnableTrading);
   bool   isPaused    = (g_dailyEquityTradingBlocked || TradingHaltedUntilNextFlip || (TradeMonitoringLog != ""));

   string btnText;
   color  btnBg;
   color  btnTxt;
   color  btnBrd;

   if(isStopped)
     {
      btnText = "TRADING STOPPED (CLICK TO RESUME)";
      btnBg   = C'190,30,30';   // Red
      btnTxt  = clrWhite;
      btnBrd  = clrWhite;
     }
   else
      if(isPaused)
        {
         btnText = "TRADING PAUSED (CLICK TO RESUME)";
         btnBg   = C'220,180,20';  // Yellow / Gold
         btnTxt  = clrBlack;       // Crisp black text on yellow
         btnBrd  = clrGold;
        }
      else
        {
         btnText = "TRADING RUNNING (CLICK TO PAUSE)";
         btnBg   = C'22,145,55';   // Vibrant Green
         btnTxt  = clrWhite;
         btnBrd  = clrLime;
        }

   CreateDashboardButton(btnName, btnText, x + 20, y + 700, w - 20, 32, btnBg, btnTxt, btnBrd);
  }


//====================================================================
// 5. VISIBILITY TOGGLE & THROTTLED DASHBOARD UPDATE
//====================================================================
//+------------------------------------------------------------------+
//| ToggleDashboardsVisibility                                       |
//| User clicks SHOW/HIDE Dashboard button:                          |
//| - Toggles g_dashboardsUserHidden state                           |
//| - When HIDING: deletes left and right dashboard objects          |
//| - When SHOWING: recreates left and right dashboard objects       |
//| - Refreshes top center toolbar and chart immediately             |
//+------------------------------------------------------------------+
void ToggleDashboardsVisibility()
  {
   g_dashboardsUserHidden = !g_dashboardsUserHidden;
   if(g_dashboardsUserHidden)
     {
      DeleteDashboardObjects();
      DeleteLeftLiveOrdersDashboardObjects(true);
      DeleteCheckpointObjects(); // LIVE 1034: Hide L-CP / H-CP lines, labels & legend with dashboard
      UpdateDayEquityTargetBarStandalone();
      Print(">>> [UI] SHOW/HIDE Dashboard: User clicked HIDE. Dashboards & checkpoint lines hidden, Day Equity Target Bar retained.");
     }
   else
     {
      Print(">>> [UI] SHOW/HIDE Dashboard: User clicked SHOW. Left and right dashboards restored on chart (refresh every 30s).");
      LastDashboardUpdateMs  = GetTickCount();
      LastDashboardUpdateSec = TimeCurrent();
      DailyProtectionState activeState = GetCurrentDailyState();
      if(ShowDashboard)
         UpdateDashboard(activeState);
      if(ShowLeftLiveOrdersDashboard)
        {
         // LIVE 9039: Delete kept DEQTGT/DEQINFO before recreating BG so target rows always render ON TOP of BG (MT4 creation order)
         DeleteLeftLiveOrdersDashboardObjects(false);
         UpdateLeftLiveOrdersDashboard(true);
        }
      UpdateCheckpointsMonitor(true); // LIVE 1034: Restore L-CP / H-CP lines, labels & legend with dashboard
     }

   if(ShowTopCenterDubaiTime)
      UpdateTopCenterDubaiTimeDisplay(true);
   ChartRedraw(0);
  }


//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void UpdateDashboardsThrottled(DailyProtectionState &state, bool force = false)
  {
   if(g_testerFastVisualsActive && !force)
      return;
   if(g_dashboardsUserHidden && !force)
      return;

   bool isVisTester   = (IsTesting() && IsVisualMode());
   bool isInstantDemo = (!IsTesting() && IsDemo() && InpDemoInstantDashboard);
   datetime nowSec = TimeCurrent();
   uint now = GetTickCount();
   if(!force && !isInstantDemo)
     {
      if(isVisTester)
        {
         if(!InpTesterInstantDashboard && InpTesterDashboardIntervalSec > 0 &&
            LastDashboardUpdateSec > 0 && nowSec >= LastDashboardUpdateSec &&
            (nowSec - LastDashboardUpdateSec) < InpTesterDashboardIntervalSec)
            return;
        }
      else
        {
         uint interval = (uint)MathMax(500, DashboardUpdateIntervalMs);
         if(LastDashboardUpdateMs != 0 && (uint)(now - LastDashboardUpdateMs) < interval)
            return;
        }
     }
   LastDashboardUpdateMs  = now;
   LastDashboardUpdateSec = nowSec;

   if(ShowDashboard && !g_dashboardsUserHidden)
      UpdateDashboard(state);
   if(ShowLeftLiveOrdersDashboard)
      UpdateLeftLiveOrdersDashboard(true);
   else
     {
      if(ShowTopCenterDubaiTime)
         UpdateTopCenterDubaiTimeDisplay(true);
      ChartRedraw(0);
     }
  }

