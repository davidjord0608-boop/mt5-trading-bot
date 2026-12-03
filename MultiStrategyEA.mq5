//+------------------------------------------------------------------+
//|                                          MultiStrategyEA.mq5     |
//|                        Bot multi-stratégies pour MetaTrader 5    |
//|          SMA / RSI / MACD + SL/TP + Trailing Stop + Trend Filter |
//+------------------------------------------------------------------+
#property copyright "Educational Purpose Only"
#property link      "https://github.com/davidjord0608-boop/mt5-trading-bot"
#property version   "1.10"
#property strict
#property description "EA multi-stratégies avec Trailing Stop et filtre de tendance"

#include <Trade\Trade.mqh>

//--- Enumération des stratégies
enum ENUM_STRATEGY
{
   STRATEGY_SMA  = 0,  // SMA Cross
   STRATEGY_RSI  = 1,  // RSI
   STRATEGY_MACD = 2   // MACD
};

//--- Paramètres généraux
input group "=== Paramètres Généraux ==="
input ENUM_STRATEGY Strategy         = STRATEGY_SMA;  // Stratégie à utiliser
input double        LotSize          = 0.10;          // Taille du lot
input int           StopLossPoints   = 500;           // Stop-Loss (points)
input int           TakeProfitPoints = 1000;          // Take-Profit (points)
input int           MagicNumber      = 202412;        // Magic Number
input int           Slippage         = 10;            // Slippage max
input bool          OnlyOnePosition  = true;          // Une seule position à la fois

//--- Trailing Stop
input group "=== Trailing Stop ==="
input bool UseTrailingStop   = true;   // Activer le Trailing Stop
input int  TrailingStart     = 300;    // Démarrage du trailing (points de profit)
input int  TrailingStep      = 50;     // Pas du trailing (points)

//--- Filtre de tendance
input group "=== Filtre de Tendance ==="
input bool             UseTrendFilter = true;           // Activer le filtre de tendance
input ENUM_TIMEFRAMES  TrendTimeframe = PERIOD_H1;      // Timeframe du filtre
input int              TrendMAPeriod  = 50;             // Période de la MA de tendance
input ENUM_MA_METHOD   TrendMAMethod  = MODE_SMA;       // Type de MA

//--- Paramètres SMA
input group "=== Paramètres SMA ==="
input int FastMA = 10;   // Période MA rapide
input int SlowMA = 30;   // Période MA lente

//--- Paramètres RSI
input group "=== Paramètres RSI ==="
input int    RSIPeriod     = 14;  // Période RSI
input double RSIOverbought = 70;  // Niveau de surachat
input double RSIOversold   = 30;  // Niveau de survente

//--- Paramètres MACD
input group "=== Paramètres MACD ==="
input int MACDFast   = 12;  // Période rapide MACD
input int MACDSlow   = 26;  // Période lente MACD
input int MACDSignal = 9;   // Période Signal MACD

//--- Objets globaux
CTrade trade;
int handleMA_Fast, handleMA_Slow;
int handleRSI;
int handleMACD;
int handleTrendMA;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(Slippage);
   trade.SetTypeFilling(ORDER_FILLING_IOC);

   // Handles stratégie
   if(Strategy == STRATEGY_SMA)
   {
      handleMA_Fast = iMA(_Symbol, PERIOD_CURRENT, FastMA, 0, MODE_SMA, PRICE_CLOSE);
      handleMA_Slow = iMA(_Symbol, PERIOD_CURRENT, SlowMA, 0, MODE_SMA, PRICE_CLOSE);

      if(handleMA_Fast == INVALID_HANDLE || handleMA_Slow == INVALID_HANDLE)
      {
         Print("Erreur création moyennes mobiles");
         return INIT_FAILED;
      }
   }
   else if(Strategy == STRATEGY_RSI)
   {
      handleRSI = iRSI(_Symbol, PERIOD_CURRENT, RSIPeriod, PRICE_CLOSE);
      if(handleRSI == INVALID_HANDLE)
      {
         Print("Erreur création RSI");
         return INIT_FAILED;
      }
   }
   else if(Strategy == STRATEGY_MACD)
   {
      handleMACD = iMACD(_Symbol, PERIOD_CURRENT, MACDFast, MACDSlow, MACDSignal, PRICE_CLOSE);
      if(handleMACD == INVALID_HANDLE)
      {
         Print("Erreur création MACD");
         return INIT_FAILED;
      }
   }

   // Handle filtre de tendance
   if(UseTrendFilter)
   {
      handleTrendMA = iMA(_Symbol, TrendTimeframe, TrendMAPeriod, 0, TrendMAMethod, PRICE_CLOSE);
      if(handleTrendMA == INVALID_HANDLE)
      {
         Print("Erreur création MA de tendance");
         return INIT_FAILED;
      }
   }

   Print("MultiStrategyEA v1.10 initialisé | Stratégie: ", EnumToString(Strategy),
         " | Trailing: ", UseTrailingStop, " | TrendFilter: ", UseTrendFilter);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(handleMA_Fast  != INVALID_HANDLE) IndicatorRelease(handleMA_Fast);
   if(handleMA_Slow  != INVALID_HANDLE) IndicatorRelease(handleMA_Slow);
   if(handleRSI      != INVALID_HANDLE) IndicatorRelease(handleRSI);
   if(handleMACD     != INVALID_HANDLE) IndicatorRelease(handleMACD);
   if(handleTrendMA  != INVALID_HANDLE) IndicatorRelease(handleTrendMA);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Gestion du Trailing Stop à chaque tick
   if(UseTrailingStop)
      ManageTrailingStop();

   // Signaux uniquement sur nouvelle bougie
   static datetime lastBarTime = 0;
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);

   if(currentBarTime == lastBarTime)
      return;

   lastBarTime = currentBarTime;

   // Si on autorise une seule position et qu'il y en a déjà une
   if(OnlyOnePosition && HasOpenPosition())
      return;

   int signal = GetSignal();

   // Application du filtre de tendance
   if(UseTrendFilter && signal != 0)
   {
      int trend = GetTrendDirection();
      if(signal == 1 && trend != 1)  signal = 0;   // Achat uniquement en tendance haussière
      if(signal == -1 && trend != -1) signal = 0; // Vente uniquement en tendance baissière
   }

   if(signal == 1)
      OpenBuy();
   else if(signal == -1)
      OpenSell();
}

//+------------------------------------------------------------------+
//| Vérifie s'il existe une position ouverte par cet EA              |
//+------------------------------------------------------------------+
bool HasOpenPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetSymbol(i) == _Symbol && PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Direction de la tendance (filtre)                                |
//| Retourne : 1 = haussière, -1 = baissière, 0 = neutre            |
//+------------------------------------------------------------------+
int GetTrendDirection()
{
   double ma[];
   ArraySetAsSeries(ma, true);

   if(CopyBuffer(handleTrendMA, 0, 0, 2, ma) < 2)
      return 0;

   double price = iClose(_Symbol, TrendTimeframe, 0);

   if(price > ma[0])
      return 1;   // Tendance haussière
   if(price < ma[0])
      return -1;  // Tendance baissière

   return 0;
}

//+------------------------------------------------------------------+
//| Gestion du Trailing Stop                                         |
//+------------------------------------------------------------------+
void ManageTrailingStop()
{
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != MagicNumber) continue;

      double openPrice  = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL  = PositionGetDouble(POSITION_SL);
      double currentTP  = PositionGetDouble(POSITION_TP);
      long   posType    = PositionGetInteger(POSITION_TYPE);

      if(posType == POSITION_TYPE_BUY)
      {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double profitPoints = (bid - openPrice) / point;

         if(profitPoints >= TrailingStart)
         {
            double newSL = NormalizeDouble(bid - TrailingStep * point, digits);

            // On ne déplace le SL que s'il s'améliore
            if(newSL > currentSL || currentSL == 0)
            {
               if(trade.PositionModify(ticket, newSL, currentTP))
                  Print("Trailing BUY | Nouveau SL: ", newSL);
            }
         }
      }
      else if(posType == POSITION_TYPE_SELL)
      {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double profitPoints = (openPrice - ask) / point;

         if(profitPoints >= TrailingStart)
         {
            double newSL = NormalizeDouble(ask + TrailingStep * point, digits);

            if(newSL < currentSL || currentSL == 0)
            {
               if(trade.PositionModify(ticket, newSL, currentTP))
                  Print("Trailing SELL | Nouveau SL: ", newSL);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Récupère le signal selon la stratégie                            |
//+------------------------------------------------------------------+
int GetSignal()
{
   if(Strategy == STRATEGY_SMA)  return GetSMASignal();
   if(Strategy == STRATEGY_RSI)  return GetRSISignal();
   if(Strategy == STRATEGY_MACD) return GetMACDSignal();
   return 0;
}

//+------------------------------------------------------------------+
//| Signal SMA Cross                                                 |
//+------------------------------------------------------------------+
int GetSMASignal()
{
   double maFast[], maSlow[];
   ArraySetAsSeries(maFast, true);
   ArraySetAsSeries(maSlow, true);

   if(CopyBuffer(handleMA_Fast, 0, 0, 3, maFast) < 3) return 0;
   if(CopyBuffer(handleMA_Slow, 0, 0, 3, maSlow) < 3) return 0;

   if(maFast[1] <= maSlow[1] && maFast[0] > maSlow[0]) return 1;  // Golden Cross
   if(maFast[1] >= maSlow[1] && maFast[0] < maSlow[0]) return -1; // Death Cross
   return 0;
}

//+------------------------------------------------------------------+
//| Signal RSI                                                       |
//+------------------------------------------------------------------+
int GetRSISignal()
{
   double rsi[];
   ArraySetAsSeries(rsi, true);

   if(CopyBuffer(handleRSI, 0, 0, 3, rsi) < 3) return 0;

   if(rsi[1] <= RSIOversold && rsi[0] > RSIOversold) return 1;
   if(rsi[1] >= RSIOverbought && rsi[0] < RSIOverbought) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Signal MACD                                                      |
//+------------------------------------------------------------------+
int GetMACDSignal()
{
   double macdMain[], macdSignal[];
   ArraySetAsSeries(macdMain, true);
   ArraySetAsSeries(macdSignal, true);

   if(CopyBuffer(handleMACD, 0, 0, 3, macdMain) < 3) return 0;
   if(CopyBuffer(handleMACD, 1, 0, 3, macdSignal) < 3) return 0;

   if(macdMain[1] <= macdSignal[1] && macdMain[0] > macdSignal[0]) return 1;
   if(macdMain[1] >= macdSignal[1] && macdMain[0] < macdSignal[0]) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Ouvre une position d'achat                                       |
//+------------------------------------------------------------------+
void OpenBuy()
{
   double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits= (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double sl = (StopLossPoints > 0)  ? NormalizeDouble(ask - StopLossPoints * point, digits) : 0;
   double tp = (TakeProfitPoints > 0)? NormalizeDouble(ask + TakeProfitPoints * point, digits) : 0;

   if(trade.Buy(LotSize, _Symbol, ask, sl, tp, "MultiStrategyEA Buy"))
      Print("BUY ouvert | SL: ", sl, " | TP: ", tp);
   else
      Print("Erreur BUY: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
}

//+------------------------------------------------------------------+
//| Ouvre une position de vente                                      |
//+------------------------------------------------------------------+
void OpenSell()
{
   double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits= (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double sl = (StopLossPoints > 0)  ? NormalizeDouble(bid + StopLossPoints * point, digits) : 0;
   double tp = (TakeProfitPoints > 0)? NormalizeDouble(bid - TakeProfitPoints * point, digits) : 0;

   if(trade.Sell(LotSize, _Symbol, bid, sl, tp, "MultiStrategyEA Sell"))
      Print("SELL ouvert | SL: ", sl, " | TP: ", tp);
   else
      Print("Erreur SELL: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
}
//+------------------------------------------------------------------+