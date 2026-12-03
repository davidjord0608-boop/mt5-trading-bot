# MT5 Trading Bot 📈

Expert Advisor multi-stratégies pour **MetaTrader 5** avec **Trailing Stop** et **filtre de tendance**.

**⚠️ AVERTISSEMENT**  
Ce bot est fourni à but **éducatif uniquement**. Le trading comporte un risque élevé de perte de capital. Ce n'est pas un conseil financier.

## Fonctionnalités

- 3 stratégies : **SMA Cross**, **RSI**, **MACD**
- **Stop-Loss** et **Take-Profit** fixes
- **Trailing Stop** intelligent
- **Filtre de tendance** (moyenne mobile sur timeframe supérieur)
- Une seule position à la fois (option)

## Nouveautés v1.10

| Fonction | Description |
|----------|-------------|
| **Trailing Stop** | Déplace automatiquement le Stop-Loss une fois un certain profit atteint |
| **Filtre de tendance** | N'autorise les achats qu'en tendance haussière et les ventes qu'en tendance baissière |

## Installation dans MetaTrader 5

1. Télécharge `MultiStrategyEA.mq5`
2. Dans MT5 → **Fichier → Ouvrir le dossier de données**
3. Place le fichier dans `MQL5/Experts/`
4. Actualise le Navigateur (clic droit → Actualiser)
5. Ouvre le fichier dans MetaEditor et appuie sur **F7** pour compiler
6. Glisse le bot sur un graphique
7. Coche **Autoriser le trading algorithmique**
8. Active le bouton **AutoTrading** (vert)

## Paramètres importants

### Généraux
| Paramètre | Description | Défaut |
|-----------|-------------|--------|
| `Strategy` | 0=SMA, 1=RSI, 2=MACD | 0 |
| `LotSize` | Taille du lot | 0.10 |
| `StopLossPoints` | Stop-Loss initial (points) | 500 |
| `TakeProfitPoints` | Take-Profit (points) | 1000 |
| `OnlyOnePosition` | Une seule position max | true |

### Trailing Stop
| Paramètre | Description | Défaut |
|-----------|-------------|--------|
| `UseTrailingStop` | Activer le trailing | true |
| `TrailingStart` | Profit minimum avant activation (points) | 300 |
| `TrailingStep` | Distance du trailing (points) | 50 |

### Filtre de Tendance
| Paramètre | Description | Défaut |
|-----------|-------------|--------|
| `UseTrendFilter` | Activer le filtre | true |
| `TrendTimeframe` | Timeframe de la tendance | H1 |
| `TrendMAPeriod` | Période de la MA | 50 |
| `TrendMAMethod` | Type de MA (SMA, EMA...) | SMA |

## Comment ça marche ?

### Trailing Stop
Une fois que le trade est en profit d’au moins `TrailingStart` points, le Stop-Loss est déplacé automatiquement pour suivre le prix à une distance de `TrailingStep` points. Cela permet de protéger les gains.

### Filtre de tendance
Le bot regarde une moyenne mobile sur un timeframe plus élevé (ex: H1).  
- **Achat** uniquement si le prix est **au-dessus** de cette MA  
- **Vente** uniquement si le prix est **en-dessous** de cette MA  

Cela évite de trader contre la tendance principale.

## Conseils

1. Teste toujours d’abord sur un **compte démo**
2. Utilise le **Strategy Tester** de MT5 pour optimiser les paramètres
3. Adapte `StopLossPoints` et `TrailingStart` selon le symbole et le timeframe
4. Sur les indices ou l’or, les points sont différents → ajuste en conséquence

## Structure

```
.
├── MultiStrategyEA.mq5   # Expert Advisor principal (v1.10)
└── README.md
```

## Licence

MIT
