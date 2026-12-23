# SMCFVGSweep_GrowAlgo (Pine Script v5 & MQL5)

A multi-timeframe **Smart Money Concepts (SMC)** trading strategy built with **Grow Algo** (`@growalgobot`) for **TradingView (Pine Script v5)** and **MetaTrader 5 (MQL5)** with 1-to-1 logic parity.

Designed with strict **anti-repainting architecture**, dynamic Fair Value Gap (FVG) tracking with automatic mitigation, liquidity sweep confirmation, session Killzones, and multi-stage risk management.

---

## Core Strategy Logic

- **Higher Timeframe (HTF) Structure & Trend:** Automatically detects Swing Highs/Lows (`Swing Lookback = 5`) and plots **BOS** (Break of Structure) and **CHoCH** (Change of Character) on closed HTF bars without repainting.
- **Dynamic FVG Engine with Mitigation:** Detects HTF Fair Value Gaps, stores up to 10 active zones, and automatically marks/grays out zones once price fills **50%** (Consequent Encroachment) or **100%** of the imbalance.
- **Lower Timeframe (LTF) Entry Confluence:**
  1. Aligned strictly with the active HTF trend.
  2. Candle intersects an active HTF FVG zone (`low <= top && high >= bottom`).
  3. **Liquidity Sweep:** Wick pierces the local swing high/low over the last `N` bars while the body closes back inside.
  4. **Displacement Filter:** Candle body meets the minimum `Body / ATR(14)` threshold (`0.3`).
- **Killzone Session Filter:** Restricts entries to London and New York trading windows (UTC).
- **Two-Stage Risk & Trade Management:**
  - Dynamic lot sizing based on `% of Account Equity` and Stop Loss distance.
  - Stop Loss placed behind the liquidity sweep wick + customizable `ATR(14)` buffer.
  - **Partial Take Profit:** Closes 50% at **TP1 (1.5R)** and automatically moves Stop Loss to **Breakeven**.
  - Closes the remaining 50% at **TP2 (3.0R)** or early upon an opposing HTF **CHoCH**.
- **Live On-Chart Dashboard (HUD):** Displays real-time HTF trend bias, active FVG count, Killzone status, and account risk %.

---

## MetaTrader 5 (`.mq5`) Engineering Highlights

- **Wilder's RMA ATR(14):** Implements true Wilder's smoothed ATR directly in code instead of MT5's default SMA-based `iATR()`, ensuring mathematical parity with TradingView's `ta.atr(14)`.
- **Broker UTC Offset (`InpBrokerUTCOffset`):** Converts closed signal bar timestamps (`bar[1].time`) into UTC so London/NY Killzones align regardless of broker server timezone.
- **Hedging & Netting Support:** Automatically splits entries into two tickets (`SMC_TP1` / `SMC_TP2`) on Hedging accounts or executes partial closes on Netting accounts, with free-margin checks and persistent `GlobalVariables` state recovery across terminal restarts.

---

## Default Parameters

| Parameter | Default | Description |
| :--- | :--- | :--- |
| **HTF Timeframe** | `H1` (`60`) | Higher timeframe for BOS/CHoCH and FVG detection |
| **HTF Swing Lookback** | `5` | Left/right pivot bars for HTF swing detection |
| **Max Active FVGs** | `10` | Maximum concurrent dynamic FVG zones tracked (FIFO) |
| **FVG Mitigation Mode** | `50% Zone` | Trigger zone mitigation at 50% midpoint or 100% full fill |
| **Liquidity Sweep Lookback** | `10` | Lookback bars for local liquidity sweep detection |
| **Min Body / ATR** | `0.3` | Minimum displacement candle body relative to ATR(14) |
| **Killzones (UTC)** | `07:00–10:00` / `12:00–15:00` | London and New York session windows |
| **Broker UTC Offset (MT5)** | `2` | Broker server offset from UTC in hours *(adjust to your broker)* |
| **Account Risk** | `1.0%` | Risk per trade calculated from Account Equity |
| **SL ATR Buffer** | `0.5` | Extra ATR(14) cushion beyond the sweep wick |
| **TP1 / Partial Close** | `1.5R` (`50%`) | First target + automatic Breakeven activation |
| **TP2** | `3.0R` | Final target (or early exit on opposing HTF CHoCH) |

---

## Initial Backtest Results (Out-of-the-Box Defaults)

- **TradingView (`.pine`) — XAUUSD M15 (Oct 1 – Dec 19, 2026):** `+5.35%` closed equity in high-selectivity mode, with zero drawdown below starting capital.
- **MetaTrader 5 (`.mq5`) — XAUUSD M15 (1-Year Full Run):** Experienced `<20%` peak drawdown before recovering to finish at **`+15%` net return** on untouched default settings.

*Note: Results are presented as an unoptimized baseline. Calibrate the ATR buffer, Killzone hours, and `InpBrokerUTCOffset` for your specific asset and broker.*

---

## Installation

- **TradingView (`.pine`):** Open **Pine Editor** → Create new script → Delete default template → Paste code → Click **Add to chart**.
- **MetaTrader 5 (`.mq5`):** Open MetaEditor (`F4`) → Save file to `MQL5/Experts/` → Press **Compile (`F7`)** *(compiles with 0 errors, 0 warnings)* → Attach to chart and set `InpBrokerUTCOffset`.

---

## Disclaimer

This software is provided for educational and research purposes only and does not constitute financial advice. Always backtest and forward-test on a **DEMO account** before risking real capital.

---

### Build & Port Your Own Strategies
Turn trading ideas into compilation-ready MQL4, MQL5, or Pine Script v5 code — or port existing scripts 1-to-1 across platforms:
- **AI Bot Builder:** [@growalgobot](https://t.me/growalgobot)
- **Community Chat:** [@growalgo_chat](https://t.me/growalgo_chat)
