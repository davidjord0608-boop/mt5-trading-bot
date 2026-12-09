//+------------------------------------------------------------------+
//|                                      M1MultiAssetScalper.mq5     |
//| Multi-asset M1 scalper: EMA trend + RSI + ATR risk management     |
//| Starts in demo mode. No profit guarantee.                         |
//+------------------------------------------------------------------+
#property copyright "Educational Purpose Only"
#property version   "1.00"
#property strict
#property description "Multi-asset M1 scalper with ATR SL/TP, break-even and trailing stop"

#include <Trade/Trade.mqh>

input group "=== Marchés ==="
input string InpSymbols = "XAUUSD,BTCUSD,EURUSD,GBPUSD,USDJPY";
input ENUM_TIMEFRAMES InpTimeframe = PERIOD_M1;
input int InpTimerSeconds = 1;

input group "=== Signal de scalping ==="
input int InpFastEMA = 9;
input int InpSlowEMA = 21;
input int InpRSIPeriod = 14;
input double InpBuyRSIMin = 52.0;
input double InpBuyRSIMax = 70.0;
input double InpSellRSIMin = 30.0;
input double InpSellRSIMax = 48.0;
input int InpATRPeriod = 14;

input group "=== Volume et exécution ==="
input double InpFixedLot = 0.01;
input int InpMaxPositions = 3;
input int InpMaxDeviationPoints = 20;
input ulong InpMagic = 20261209;
input double InpMaxSpreadToATR = 0.12; // Spread maximum = 12% de l'ATR
input double InpDailyEquityLossLimitPct = 3.0;

input group "=== Stop-Loss et Take-Profit ==="
input double InpSL_ATR_Multiplier = 1.5;
input double InpTP_ATR_Multiplier = 1.8;

input group "=== Protection des bénéfices ==="
input bool InpUseBreakEven = true;
input double InpBreakEvenTriggerATR = 0.8;
input double InpBreakEvenLockATR = 0.10;
input bool InpUseTrailing = true;
input double InpTrailingStartATR = 1.2;
input double InpTrailingDistanceATR = 0.8;
input double InpTrailingStepATR = 0.10;

struct SymbolState
{
   string name;
   int fastHandle;
   int slowHandle;
   int rsiHandle;
   int atrHandle;
   datetime lastBar;
};

CTrade trade;
SymbolState states[];
int stateCount = 0;
int currentDay = -1;
double dayStartEquity = 0.0;
bool dailyLossLock = false;

//+------------------------------------------------------------------+
double NormalizeVolume(const string symbol, double volume)
{
   double minVol = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double maxVol = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) return 0.0;

   volume = MathMax(minVol, MathMin(maxVol, volume));
   volume = MathFloor(volume / step + 1e-8) * step;

   int digits = 2;
   if(step < 0.01) digits = 3;
   if(step < 0.001) digits = 4;
   return NormalizeDouble(volume, digits);
}

//+------------------------------------------------------------------+
void RefreshDailyEquityGuard()
{
   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);

   if(currentDay != now.day_of_year)
   {
      currentDay = now.day_of_year;
      dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      dailyLossLock = false;
      Print("Nouveau jour de trading. Equity de référence: ", dayStartEquity);
   }

   if(dayStartEquity > 0.0 && InpDailyEquityLossLimitPct > 0.0)
   {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double lossPct = 100.0 * (dayStartEquity - equity) / dayStartEquity;
      if(lossPct >= InpDailyEquityLossLimitPct)
      {
         dailyLossLock = true;
         Print("Protection journalière activée. Perte equity: ", lossPct, "%");
      }
   }
}

//+------------------------------------------------------------------+
bool HasOurPosition(const string symbol)
{
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
int CountOurPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         count++;
   }
   return count;
}

//+------------------------------------------------------------------+
double MinimumStopDistance(const string symbol)
{
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   long stops = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freeze = SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return (double)MathMax(stops, freeze) * point;
}

//+------------------------------------------------------------------+
void ManageSymbolPositions(const string symbol, const double atr)
{
   if(atr <= 0.0) return;

   MqlTick tick;
   if(!SymbolInfoTick(symbol, tick)) return;

   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double minDistance = MinimumStopDistance(symbol);

   for(int i = PositionsTotal() - 1; i >= 0; --i)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      long type = PositionGetInteger(POSITION_TYPE);
      double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
      double oldSL = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      double newSL = oldSL;
      bool improve = false;

      if(type == POSITION_TYPE_BUY)
      {
         double profitDistance = tick.bid - openPrice;

         if(InpUseBreakEven && profitDistance >= atr * InpBreakEvenTriggerATR)
         {
            double beSL = openPrice + atr * InpBreakEvenLockATR;
            if((oldSL == 0.0 || beSL > newSL) && beSL <= tick.bid - minDistance)
            {
               newSL = beSL;
               improve = true;
            }
         }

         if(InpUseTrailing && profitDistance >= atr * InpTrailingStartATR)
         {
            double trailSL = tick.bid - atr * InpTrailingDistanceATR;
            if((oldSL == 0.0 || trailSL > newSL + atr * InpTrailingStepATR) &&
               trailSL <= tick.bid - minDistance)
            {
               newSL = trailSL;
               improve = true;
            }
         }

         if(improve && (oldSL == 0.0 || newSL > oldSL + point))
         {
            newSL = NormalizeDouble(newSL, digits);
            if(!trade.PositionModify(ticket, newSL, tp))
               Print("Echec modification SL BUY ", symbol, " #", ticket,
                     " : ", trade.ResultRetcodeDescription());
         }
      }
      else if(type == POSITION_TYPE_SELL)
      {
         double profitDistance = openPrice - tick.ask;

         if(InpUseBreakEven && profitDistance >= atr * InpBreakEvenTriggerATR)
         {
            double beSL = openPrice - atr * InpBreakEvenLockATR;
            if((oldSL == 0.0 || beSL < newSL) && beSL >= tick.ask + minDistance)
            {
               newSL = beSL;
               improve = true;
            }
         }

         if(InpUseTrailing && profitDistance >= atr * InpTrailingStartATR)
         {
            double trailSL = tick.ask + atr * InpTrailingDistanceATR;
            if((oldSL == 0.0 || trailSL < newSL - atr * InpTrailingStepATR) &&
               trailSL >= tick.ask + minDistance)
            {
               newSL = trailSL;
               improve = true;
            }
         }

         if(improve && (oldSL == 0.0 || newSL < oldSL - point))
         {
            newSL = NormalizeDouble(newSL, digits);
            if(!trade.PositionModify(ticket, newSL, tp))
               Print("Echec modification SL SELL ", symbol, " #", ticket,
                     " : ", trade.ResultRetcodeDescription());
         }
      }
   }
}

//+------------------------------------------------------------------+
int GetEntrySignal(const int index, double &atrValue)
{
   double fast[], slow[], rsi[], atr[];
   MqlRates rates[];
   ArrayResize(fast, 3);
   ArrayResize(slow, 3);
   ArrayResize(rsi, 3);
   ArrayResize(atr, 3);
   ArrayResize(rates, 3);

   ArraySetAsSeries(fast, true);
   ArraySetAsSeries(slow, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(atr, true);
   ArraySetAsSeries(rates, true);

   if(CopyBuffer(states[index].fastHandle, 0, 0, 3, fast) < 3) return 0;
   if(CopyBuffer(states[index].slowHandle, 0, 0, 3, slow) < 3) return 0;
   if(CopyBuffer(states[index].rsiHandle, 0, 0, 3, rsi) < 3) return 0;
   if(CopyBuffer(states[index].atrHandle, 0, 0, 3, atr) < 3) return 0;
   if(CopyRates(states[index].name, InpTimeframe, 0, 3, rates) < 3) return 0;

   atrValue = atr[1];
   if(atrValue <= 0.0) return 0;

   // Signaux confirmés sur la dernière bougie clôturée (index 1).
   bool bullish = fast[1] > slow[1] && rates[1].close > fast[1] &&
                  rates[1].close > rates[2].close &&
                  rsi[1] >= InpBuyRSIMin && rsi[1] <= InpBuyRSIMax;

   bool bearish = fast[1] < slow[1] && rates[1].close < fast[1] &&
                  rates[1].close < rates[2].close &&
                  rsi[1] >= InpSellRSIMin && rsi[1] <= InpSellRSIMax;

   if(bullish) return 1;
   if(bearish) return -1;
   return 0;
}

//+------------------------------------------------------------------+
bool SpreadIsAcceptable(const string symbol, const double atr)
{
   MqlTick tick;
   if(!SymbolInfoTick(symbol, tick) || atr <= 0.0) return false;

   double spread = tick.ask - tick.bid;
   return (spread > 0.0 && spread <= atr * InpMaxSpreadToATR);
}

//+------------------------------------------------------------------+
void TryOpenTrade(const int index, const int signal, const double atr)
{
   string symbol = states[index].name;
   if(signal == 0 || dailyLossLock) return;
   if(CountOurPositions() >= InpMaxPositions) return;
   if(HasOurPosition(symbol)) return;
   if(!SpreadIsAcceptable(symbol, atr)) return;

   MqlTick tick;
   if(!SymbolInfoTick(symbol, tick)) return;

   double volume = NormalizeVolume(symbol, InpFixedLot);
   if(volume <= 0.0) return;

   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double minDistance = MinimumStopDistance(symbol);
   double slDistance = MathMax(atr * InpSL_ATR_Multiplier, minDistance + 2.0 * SymbolInfoDouble(symbol, SYMBOL_POINT));
   double tpDistance = MathMax(atr * InpTP_ATR_Multiplier, minDistance + 2.0 * SymbolInfoDouble(symbol, SYMBOL_POINT));

   trade.SetTypeFillingBySymbol(symbol);

   bool sent = false;
   if(signal > 0)
   {
      double sl = NormalizeDouble(tick.ask - slDistance, digits);
      double tp = NormalizeDouble(tick.ask + tpDistance, digits);
      sent = trade.Buy(volume, symbol, 0.0, sl, tp, "M1 Scalper BUY");
   }
   else
   {
      double sl = NormalizeDouble(tick.bid + slDistance, digits);
      double tp = NormalizeDouble(tick.bid - tpDistance, digits);
      sent = trade.Sell(volume, symbol, 0.0, sl, tp, "M1 Scalper SELL");
   }

   if(sent)
      Print(signal > 0 ? "BUY envoyé: " : "SELL envoyé: ", symbol,
            " volume=", volume, " retcode=", trade.ResultRetcode(),
            " ", trade.ResultRetcodeDescription());
   else
      Print("Ordre refusé ", symbol, " : ", trade.ResultRetcode(),
            " - ", trade.ResultRetcodeDescription());
}

//+------------------------------------------------------------------+
void ProcessAllSymbols()
{
   RefreshDailyEquityGuard();

   for(int i = 0; i < stateCount; ++i)
   {
      double atr = 0.0;
      double atrBuffer[];
      ArrayResize(atrBuffer, 2);
      ArraySetAsSeries(atrBuffer, true);

      if(CopyBuffer(states[i].atrHandle, 0, 0, 2, atrBuffer) >= 2)
         ManageSymbolPositions(states[i].name, atrBuffer[1]);

      datetime barTime = iTime(states[i].name, InpTimeframe, 0);
      if(barTime <= 0 || barTime == states[i].lastBar) continue;

      states[i].lastBar = barTime;

      int signal = GetEntrySignal(i, atr);
      if(signal != 0)
         TryOpenTrade(i, signal, atr);
   }
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpFastEMA <= 0 || InpSlowEMA <= InpFastEMA || InpFixedLot <= 0.0 ||
      InpMaxPositions <= 0 || InpATRPeriod <= 0)
   {
      Print("Paramètres invalides.");
      return INIT_PARAMETERS_INCORRECT;
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpMaxDeviationPoints);
   trade.SetAsyncMode(false);

   string names[];
   ushort separator = StringGetCharacter(",", 0);
   int total = StringSplit(InpSymbols, separator, names);
   if(total <= 0) return INIT_FAILED;

   ArrayResize(states, total);
   for(int i = 0; i < total; ++i)
   {
      string symbol = names[i];
      StringTrimLeft(symbol);
      StringTrimRight(symbol);
      if(symbol == "") continue;

      if(!SymbolSelect(symbol, true))
      {
         Print("Symbole indisponible chez le courtier: ", symbol,
               ". Vérifier le suffixe ou le nom exact.");
         continue;
      }

      states[stateCount].name = symbol;
      states[stateCount].fastHandle = iMA(symbol, InpTimeframe, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
      states[stateCount].slowHandle = iMA(symbol, InpTimeframe, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
      states[stateCount].rsiHandle = iRSI(symbol, InpTimeframe, InpRSIPeriod, PRICE_CLOSE);
      states[stateCount].atrHandle = iATR(symbol, InpTimeframe, InpATRPeriod);
      states[stateCount].lastBar = 0;

      if(states[stateCount].fastHandle == INVALID_HANDLE ||
         states[stateCount].slowHandle == INVALID_HANDLE ||
         states[stateCount].rsiHandle == INVALID_HANDLE ||
         states[stateCount].atrHandle == INVALID_HANDLE)
      {
         Print("Erreur création indicateurs pour ", symbol);
         return INIT_FAILED;
      }
      stateCount++;
   }

   if(stateCount == 0)
   {
      Print("Aucun symbole valide. Vérifier InpSymbols et les noms du courtier.");
      return INIT_FAILED;
   }

   EventSetTimer(MathMax(1, InpTimerSeconds));
   Print("M1 Multi-Asset Scalper initialisé sur ", stateCount,
         " symbole(s). Mode de test DEMO recommandé.");
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   for(int i = 0; i < stateCount; ++i)
   {
      if(states[i].fastHandle != INVALID_HANDLE) IndicatorRelease(states[i].fastHandle);
      if(states[i].slowHandle != INVALID_HANDLE) IndicatorRelease(states[i].slowHandle);
      if(states[i].rsiHandle != INVALID_HANDLE) IndicatorRelease(states[i].rsiHandle);
      if(states[i].atrHandle != INVALID_HANDLE) IndicatorRelease(states[i].atrHandle);
   }
}

//+------------------------------------------------------------------+
void OnTick()
{
   ProcessAllSymbols();
}

//+------------------------------------------------------------------+
void OnTimer()
{
   ProcessAllSymbols();
}
//+------------------------------------------------------------------+
