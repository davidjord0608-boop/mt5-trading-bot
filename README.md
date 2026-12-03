# MT5 Trading Bot 📈

Expert Advisor (bot de trading) multi-stratégies pour **MetaTrader 5**.

**⚠️ AVERTISSEMENT**  
Ce bot est fourni à but **éducatif uniquement**. Le trading comporte un risque élevé de perte de capital. Ce n'est pas un conseil financier.

## Stratégies disponibles

| Stratégie | Description |
|-----------|-------------|
| **SMA Cross** | Croisement de deux moyennes mobiles |
| **RSI** | Relative Strength Index (survente / surachat) |
| **MACD** | Moving Average Convergence Divergence |

Toutes les stratégies incluent **Stop-Loss** et **Take-Profit** configurables.

## Installation dans MetaTrader 5

### 1. Télécharger les fichiers

```bash
git clone https://github.com/davidjord0608-boop/mt5-trading-bot.git
```

Ou télécharge simplement le fichier `MultiStrategyEA.mq5`.

### 2. Copier dans le dossier des Experts

1. Ouvre MetaTrader 5
2. Clique sur **Fichier → Ouvrir le dossier de données**
3. Va dans le dossier `MQL5/Experts/`
4. Colle le fichier `MultiStrategyEA.mq5` dedans

### 3. Compiler le bot

1. Dans MT5, ouvre l’onglet **Navigateur** (Ctrl+N)
2. Clique droit sur **Experts** → **Actualiser**
3. Double-clique sur `MultiStrategyEA` pour l’ouvrir dans MetaEditor
4. Appuie sur **F7** (ou bouton Compiler)
5. Vérifie qu’il n’y a **aucune erreur**

### 4. Attacher le bot au graphique

1. Ouvre un graphique (ex: EURUSD, XAUUSD, BTCUSD…)
2. Dans le Navigateur, glisse `MultiStrategyEA` sur le graphique
3. Dans la fenêtre qui s’ouvre :
   - Onglet **Entrées** : configure la stratégie et les paramètres
   - Onglet **Commun** : coche **Autoriser le trading algorithmique**
4. Clique sur **OK**

### 5. Activer le trading automatique

En haut de MT5, clique sur le bouton **AutoTrading** (il doit devenir vert).

## Paramètres principaux

| Paramètre | Description | Défaut |
|-----------|-------------|--------|
| `Strategy` | 0 = SMA, 1 = RSI, 2 = MACD | 0 (SMA) |
| `LotSize` | Taille du lot | 0.1 |
| `StopLossPoints` | Stop-Loss en points | 500 |
| `TakeProfitPoints` | Take-Profit en points | 1000 |
| `MagicNumber` | Numéro magique (identifie les ordres du bot) | 202412 |
| `Slippage` | Slippage max autorisé | 10 |

### Paramètres SMA
- `FastMA` = 10
- `SlowMA` = 30

### Paramètres RSI
- `RSIPeriod` = 14
- `RSIOverbought` = 70
- `RSIOversold` = 30

### Paramètres MACD
- `MACDFast` = 12
- `MACDSlow` = 26
- `MACDSignal` = 9

## Conseils d’utilisation

1. **Teste d’abord en démo** (compte démonstration).
2. Utilise le **Strategy Tester** de MT5 pour backtester.
3. Ne risque jamais plus que tu peux te permettre de perdre.
4. Commence avec de petits lots.

## Structure du projet

```
.
├── MultiStrategyEA.mq5   # Expert Advisor principal
└── README.md
```

## Licence

MIT
