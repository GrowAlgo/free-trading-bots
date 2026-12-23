# DualRegimePA_GrowAlgo (Pine Script v5 & MQL5)

A **dual-regime Price Action** trading strategy built with **Grow Algo** (`@growalgobot`) for **TradingView (Pine Script v5)** and **MetaTrader 5 (MQL5)**.

The algorithm dynamically adapts to market context by combining **Trend-Following** entries with **Mean-Reversion** (exhaustion) setups, confirmed by five classic candlestick Price Action patterns and protected by automated +1R Breakeven management.

---

## Core Strategy Logic

- **Two Independent Market Regimes (individually toggleable):**
  - **Trend-Following Mode:** Requires a rising/falling `SMA(50)` slope (`SMA[1] > SMA[2]` for Longs, `<` for Shorts) with the signal candle positioned on the trend side of the baseline (or touching and closing back on the trend side).
  - **Mean-Reversion (Exhaustion) Mode:** Looks for overextended moves beyond `SMA(50) ± (2.5 × ATR(14))` to catch sharp pullbacks back toward the mean.
- **5 Built-In Price Action Patterns (evaluated on closed bars, non-repainting):**
  1. **Pin Bar:** Rejection wick `≥ 65%` of total bar range, body `≤ 30%`, close in the favorable outer third.
  2. **Engulfing:** Opposite-color candle whose body fully engulfs the previous candle's body.
  3. **PPR (Pivot Point Reversal):** 3-bar swing exhaustion where bar `[1]` sweeps bar `[2]`'s extreme and closes past bar `[2]`'s opposite extreme.
  4. **Fakey:** Inside bar (`[2]` inside `[3]`) followed by a false breakout and close back inside the range.
  5. **Tweezers / Railway Tracks:** Opposite candles with matching highs/lows (within `0.1 × ATR`) and similar body sizes (within `15%`).
- **Flexible Exit & Risk Management:**
  - **Stop Loss:** Placed behind the detected pattern's extreme plus a configurable point buffer (`20` points default).
  - **Take Profit Modes:** Fixed **Risk-to-Reward** (`2.0R` default) or **Target SMA Line** (dynamically closes reversal trades once price touches the `SMA(50)`).
  - **Breakeven at +1R:** Automatically moves Stop Loss to the entry price once unrealized profit reaches `1R`.
  - **Position Sizing & Safety:** Supports **Fixed Lot** (`0.1`) or **Risk % of Equity** (`1.0%`), single active trade per symbol/magic, broker `StopsLevel` validation, and free-margin checks.

---

## Default Parameters

| Parameter | Default | Description |
| :--- | :--- | :--- |
| **Custom Asset (`InpSymbol`)** | `""` (Current Chart) | Optional symbol override (MT5) |
| **Trend / Reversal Modes** | `true` / `true` | Enable or disable Trend-Following and Mean-Reversion regimes |
| **Baseline SMA Period** | `50` | Trend slope baseline and optional reversal TP target |
| **ATR Period / Exhaustion Mult** | `14` / `2.5` | Volatility measure for exhaustion distance and Tweezers tolerance |
| **Pattern Toggles** | All `true` | Individual switches for Pin Bar, Engulfing, PPR, Fakey, and Tweezers |
| **Position Sizing** | `0.1` Fixed (`Risk % = false`) | Fixed Lot or dynamic `% of Equity` (`1.0%` when enabled) |
| **Take Profit Mode** | `Fixed Risk-to-Reward` | `Fixed R:R` (`2.0R`) or `Target SMA Line` (for reversal entries) |
| **SL Buffer** | `20` pts | Extra cushion beyond the pattern's High/Low extreme |
| **Move SL to Breakeven** | `true` | Moves SL to entry once trade hits `+1R` |

---

## Installation

- **TradingView (`.pine`):** Open **Pine Editor** → Create new script → Delete default template → Paste code → Click **Add to chart**.
- **MetaTrader 5 (`.mq5`):** Open MetaEditor (`F4`) → Save file to `MQL5/Experts/` → Press **Compile (`F7`)** → Attach to chart.

---

## Disclaimer

This software is provided for educational and research purposes only and does not constitute financial advice. Always backtest and forward-test on a **DEMO account** before risking real capital.

---

### Build & Port Your Own Strategies
Turn trading ideas into compilation-ready MQL4, MQL5, or Pine Script v5 code — or port existing scripts 1-to-1 across platforms:
- **AI Bot Builder:** [@growalgobot](https://t.me/growalgobot)
- **Community Chat:** [@growalgo_chat](https://t.me/growalgo_chat)
