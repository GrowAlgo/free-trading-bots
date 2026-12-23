# GrowRangeBreakoutLite_GrowAlgo (Pine Script v5 & MQL5)

A clean, modular **intraday Range Breakout** trading strategy built with **Grow Algo** (`@growalgobot`) for **TradingView (Pine Script v5)** and **MetaTrader 5 (MQL5)**.

Designed for structured breakout trading with two range-building modes (time-based session or bar count), range volatility filtering, four Stop Loss models, daily trade limits, and an automated end-of-day flat exit.

---

## Core Strategy Logic

- **Dual Range Construction Modes:**
  - **Temporal (Session):** Measures the High/Low of a customizable intraday session window (`01:00–08:00` server time by default; supports overnight windows).
  - **Mathematical (Bar Count):** Measures the High/Low of the first `N` closed bars of the trading day (`12` bars by default).
- **Range Volatility Filter:** Validates the completed range against `Min_Range_Points` (`150`) and `Max_Range_Points` (`2500`, `0` = off) to skip dead flat ranges or overextended spikes.
- **Closed-Bar Breakout Entries (Non-Repainting):**
  - **Long:** Previous bar closes strictly above Range High (`Close[1] > RangeHigh && Close[2] <= RangeHigh`).
  - **Short:** Previous bar closes strictly below Range Low (`Close[1] < RangeLow && Close[2] >= RangeLow`).
- **Daily Trade Limiter & Restart Protection:** Optional `Daily_Trade_Limit` caps execution at a maximum of **1 Buy and 1 Sell per day** and restores direction flags from trade history after terminal restarts.
- **4 Stop Loss Models:**
  - `Fixed Points` — fixed distance in points (`300`).
  - `Range Percent` — stop placed inside the range by a percentage of range height (`50%`).
  - `Money (Account Currency)` — stop distance derived from a fixed monetary risk (`$100`) and `Lot_Size`.
  - `Candle Extrema` — stop placed at the lowest low / highest high of the last `N` bars (`5`).
- **2 Take Profit Models:** Dynamic **Risk/Reward ratio** (`2.0R` default) or **Fixed Points** (`600`).
- **Position Sizing & Safety:** Supports **Fixed Lot** (`0.1`) or **Auto Risk % of Balance** (`1.0%`), with automatic broker `StopsLevel`/`FreezeLevel` padding, spread checks, volume-step normalization, and free-margin verification.
- **Hard End-of-Day Exit:** Automatically closes all open positions at `Hard_Exit_Time` (`23:45` server time) to avoid overnight gaps and swap exposure.
- **On-Chart Visuals & HUD:** Draws the shaded range box, breakout High/Low levels, signal arrows, SL/TP target lines, and a live dashboard displaying range size (in points), active SL mode, and Today's PnL.

---

## Default Parameters

| Parameter | Default | Description |
| :--- | :--- | :--- |
| **Range Mode** | `Temporal (Session)` | Choose between `Temporal` (time window) or `Mathematical` (first N bars) |
| **Range Start / End Time** | `01:00` – `08:00` | Session range window (broker server time, `HH:MM`) |
| **Math Bar Count** | `12` | Number of initial daily bars used in Mathematical mode |
| **Min / Max Range Size** | `150` / `2500` pts | Minimum and maximum valid range width (`0` disables max) |
| **Daily Trade Limit** | `true` | Restricts trading to max 1 Buy and 1 Sell per day |
| **Lot Type** | `Fixed Lot` | `Fixed Lot` (`0.1`) or `Auto Risk Percent` (`1.0%` of Balance) |
| **Stop Loss Mode** | `Fixed Points` | `Fixed Points` (`300`), `Range %` (`50%`), `Money` (`100`), or `Candle Extrema` (`5` bars) |
| **Take Profit Mode** | `Risk Reward Ratio` | `Risk/Reward` (`2.0R`) or `Fixed Points` (`600`) |
| **Close At End Of Day** | `true` (`23:45`) | Hard close all open positions at specified server time |
| **Show Objects / Dashboard** | `true` / `true` | Toggle range box, breakout rays, arrows, and live PnL HUD |

---

## Installation

- **TradingView (`.pine`):** Open **Pine Editor** → Create new script → Delete default template → Paste code → Click **Add to chart**.
- **MetaTrader 5 (`.mq5`):** Open MetaEditor (`F4`) → Save file to `MQL5/Experts/` → Press **Compile (`F7`)** → Attach to chart and adjust `Range_Start_Time` / `Range_End_Time` to your broker's server timezone.

---

## Disclaimer

This software is provided for educational and research purposes only and does not constitute financial advice. Always backtest and forward-test on a **DEMO account** before risking real capital.

---

### Build & Port Your Own Strategies
Turn trading ideas into compilation-ready MQL4, MQL5, or Pine Script v5 code — or port existing scripts 1-to-1 across platforms:
- **AI Bot Builder:** [@growalgobot](https://t.me/growalgobot)
- **Community Chat:** [@growalgo_chat](https://t.me/growalgo_chat)
