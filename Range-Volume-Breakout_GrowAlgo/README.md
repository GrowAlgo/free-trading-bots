# RangeVolumeBreakout_GrowAlgo (Pine Script v5 & MQL5)

An institutional-style **Consolidation, Volume Profile & Breakout/Fakeout Indicator** built with **Grow Algo** (`@growalgobot`) for **TradingView (Pine Script v5)** and **MetaTrader 5 (MQL5)**.

Automatically detects tight low-volatility consolidation boxes, builds an in-box Volume Profile with Point of Control (POC), filters real breakouts from liquidity sweeps using relative volume spikes, and projects Fibonacci price targets on confirmed breakouts.

---

## Core Indicator Logic

- **Consolidation Detection Engine:** Scans closed bars over a configurable lookback (`12` bars default) and triggers a range box when both volatility and trend strength compress:
  - Box Height `(Highest High − Lowest Low) ≤ ATR(14) × 2.4`
  - `ADX(14) < 25.0`
- **Relative Volume Confirmation Engine:** Compares bar volume (`Tick Volume` or `Real Volume`) against its `20`-period Simple Moving Average. A volume spike is confirmed when `Volume > Volume SMA × 1.3`.
- **Breakouts vs. Liquidity Sweeps (Closed-Bar, Non-Repainting):**
  - **Confirmed True Breakout (Gold Candle):** Candle closes outside the box boundary (`Close > Box High` or `Close < Box Low`) accompanied by a volume spike — locks the pattern, highlights the breakout candle, plots Fibonacci targets, and fires alerts.
  - **Low-Volume Break:** Price closes outside the box without volume confirmation — completes the box without firing a breakout signal or targets.
  - **Fakeout / Liquidity Sweep (Purple Candle + `FAKE HIGH` / `FAKE LOW` Tag):** Wick pierces outside the box on a volume spike, but price closes back inside the range.
- **In-Box Volume Profile & POC:** Divides each consolidation box into `8` price bins (configurable `4–30`) using Typical Price `(H + L + C) / 3`, plots a horizontal volume histogram inside the box, and highlights the highest-volume **Point of Control (POC)** level.
- **Fibonacci Target Projections:** Upon a confirmed breakout, projects two dashed extension targets based on box height — **T1 (`61.8%`)** and **T2 (`161.8%`)** — automatically clearing older targets when a new breakout forms.
- **FIFO Memory Management & Live HUD:** Retains up to `4` recent patterns (`1–10`) on the chart to prevent clutter and renders a live dashboard showing current **Status** (`SCANNING`, `CONSOLIDATION`, `BULL/BEAR BREAKOUT`, `FAKE HIGH/LOW`), **Flat Length**, **Range Height (pts & %)**, and **Volume Ratio**.
- **Multi-Channel Alerts:** Built-in support for Popup, Sound, Mobile Push, and Email notifications on confirmed breakouts and liquidity sweeps.

---

## Default Parameters

| Parameter | Default | Description |
| :--- | :--- | :--- |
| **Consolidation Lookback (`N`)** | `12` | Number of bars used to measure consolidation range (min `3`) |
| **ATR Period / Multiplier** | `14` / `2.4` | Maximum allowed box height relative to `ATR` |
| **ADX Period / Ceiling** | `14` / `25.0` | Maximum `ADX` value to confirm non-trending compression |
| **Volume Mode / SMA / Mult** | `Tick` / `20` / `1.3x` | Relative volume spike threshold (`Tick` or `Real` volume) |
| **Volume Profile & POC** | `On` (`8` bins, `0.48` width) | Toggle in-box volume histogram and Point of Control line |
| **Fibonacci Targets (`T1` / `T2`)** | `On` (`0.618` / `1.618`) | Breakout projection ratios based on consolidation box height |
| **Max Patterns on Chart** | `4` | FIFO limit for stored consolidation boxes (`1–10`) |
| **HUD Dashboard** | `On` (Top-Right) | Live status panel (configurable chart corner) |
| **Alerts** | Popup & Sound `On` | Independent toggles for Popup, Sound, Push, and Email alerts |

---

## Installation

- **TradingView (`.pine`):** Open **Pine Editor** → Create new script → Delete default template → Paste code → Click **Add to chart**.
- **MetaTrader 5 (`.mq5`):** Open MetaEditor (`F4`) → Save file to **`MQL5/Indicators/`** → Press **Compile (`F7`)** → Attach indicator to any chart.

---

## Disclaimer

This indicator is provided for educational and analytical purposes only and does not constitute financial advice. Always validate signals and risk rules on a **DEMO account** before live trading.

---

### Build & Port Your Own Indicators & Bots
Turn trading ideas into compilation-ready MQL4, MQL5, or Pine Script v5 code — or port existing scripts 1-to-1 across platforms:
- **AI Bot Builder:** [@growalgobot](https://t.me/growalgobot)
- **Community Chat:** [@growalgo_chat](https://t.me/growalgo_chat)
