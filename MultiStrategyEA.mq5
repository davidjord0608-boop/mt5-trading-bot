//+------------------------------------------------------------------+
//|                                          MultiStrategyEA.mq5     |
//|                        Bot multi-stratégies pour MetaTrader 5    |
//|                     SMA Cross / RSI / MACD + SL/TP               |
//+------------------------------------------------------------------+
#property copyright "Educational Purpose Only"
#property link      "https://github.com/davidjord0608-boop/mt5-trading-bot"
#property version   "1.00"
#property strict
#property description "Expert Advisor multi-stratégies (SMA, RSI, MACD) avec Stop-Loss et Take-Profit"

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
input ENUM_STRATEGY Strategy        = STRATEGY_SMA;  // Stratégie à utiliser
input double        LotSize         = 0.10;          // Taille du lot
input int           StopLossPoints  = 500;           // Stop-Loss (points)
input int           TakeProfitPoints= 1000;          // Take-Profit (points)
input int           MagicNumber     = 202412;        // Magic Number
input int           Slippage        = 10;            // Slippage max
input bool          OnlyOnePosition = true;          // Une seule position à la fois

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

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(Slippage);
   trade.SetTypeFilling(ORDER_FILLING_IOC);

   // Création des handles d'indicateurs selon la stratégie
   if(Strategy == STRATEGY_SMA)
   {
      handleMA_Fast = iMA(_Symbol, PERIOD_CURRENT, FastMA, 0, MODE_SMA, PRICE_CLOSE);
      handleMA_Slow = iMA(_Symbol, PERIOD_CURRENT, SlowMA, 0, MODE_SMA, PRICE_CLOSE);

      if(handleMA_Fast == INVALID_HANDLE || handleMA_Slow == INVALID_HANDLE)
      {
         Print("Erreur lors de la création des moyennes mobiles");
         return INIT_FAILED;
      }
   }
   else if(Strategy == STRATEGY_RSI)
   {
      handleRSI = iRSI(_Symbol, PERIOD_CURRENT, RSIPeriod, PRICE_CLOSE);
      if(handleRSI == INVALID_HANDLE)
      {
         Print("Erreur lors de la création du RSI");
         return INIT_FAILED;
      }
   }
   else if(Strategy == STRATEGY_MACD)
   {
      handleMACD = iMACD(_Symbol, PERIOD_CURRENT, MACDFast, MACDSlow, MACDSignal, PRICE_CLOSE);
      if(handleMACD == INVALID_HANDLE)
      {
         Print("Erreur lors de la création du MACD");
         return INIT_FAILED;
      }
   }

   Print("MultiStrategyEA initialisé - Stratégie: ", EnumToString(Strategy));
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
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // On ne trade que sur une nouvelle bougie
   static datetime lastBarTime = 0;
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);

   if(currentBarTime == lastBarTime)
      return;

   lastBarTime = currentBarTime;

   // Vérifier s'il existe déjà une position
   if(OnlyOnePosition && PositionSelect(_Symbol))
   {
      // On laisse le SL/TP gérer la sortie
      return;
   }

   int signal = GetSignal();

   if(signal == 1)       // Signal d'achat
      OpenBuy();
   else if(signal == -1) // Signal de vente
      OpenSell();
}

//+------------------------------------------------------------------+
//| Récupère le signal selon la stratégie choisie                    |
//| Retourne : 1 = Buy, -1 = Sell, 0 = Aucun                        |
//+------------------------------------------------------------------+
int GetSignal()
{
   if(Strategy == STRATEGY_SMA)
      return GetSMASignal();
   else if(Strategy == STRATEGY_RSI)
      return GetRSISignal();
   else if(Strategy == STRATEGY_MACD)
      return GetMACDSignal();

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

   // Golden Cross
   if(maFast[1] <= maSlow[1] && maFast[0] > maSlow[0])
      return 1;

   // Death Cross
   if(maFast[1] >= maSlow[1] && maFast[0] < maSlow[0])
      return -1;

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

   // Sortie de zone de survente → Achat
   if(rsi[1] <= RSIOversold && rsi[0] > RSIOversold)
      return 1;

   // Sortie de zone de surachat → Vente
   if(rsi[1] >= RSIOverbought && rsi[0] < RSIOverbought)
      return -1;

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

   // Buffer 0 = MACD, Buffer 1 = Signal
   if(CopyBuffer(handleMACD, 0, 0, 3, macdMain) < 3) return 0;
   if(CopyBuffer(handleMACD, 1, 0, 3, macdSignal) < 3) return 0;

   // Croisement haussier
   if(macdMain[1] <= macdSignal[1] && macdMain[0] > macdSignal[0])
      return 1;

   // Croisement baissier
   if(macdMain[1] >= macdSignal[1] && macdMain[0] < macdSignal[0])
      return -1;

   return 0;
}

//+------------------------------------------------------------------+
//| Ouvre une position d'achat                                       |
//+------------------------------------------------------------------+
void OpenBuy()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double sl = (StopLossPoints > 0) ? NormalizeDouble(ask - StopLossPoints * point, digits) : 0;
   double tp = (TakeProfitPoints > 0) ? NormalizeDouble(ask + TakeProfitPoints * point, digits) : 0;

   if(trade.Buy(LotSize, _Symbol, ask, sl, tp, "MultiStrategyEA Buy"))
   {
      Print("Position BUY ouverte | SL: ", sl, " | TP: ", tp);
   }
   else
   {
      Print("Erreur ouverture BUY: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
//| Ouvre une position de vente                                      |
//+------------------------------------------------------------------+
void OpenSell()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double sl = (StopLossPoints > 0) ? NormalizeDouble(bid + StopLossPoints * point, digits) : 0;
   double tp = (TakeProfitPoints > 0) ? NormalizeDouble(bid - TakeProfitPoints * point, digits) : 0;

   if(trade.Sell(LotSize, _Symbol, bid, sl, tp, "MultiStrategyEA Sell"))
   {
      Print("Position SELL ouverte | SL: ", sl, " | TP: ", tp);
   }
   else
   {
      Print("Erreur ouverture SELL: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
   }
}
//+------------------------------------------------------------------+