# Grow Algo — Free Trading Bots (MT5 / MT4 / Pine Script)

A public archive of clean, compilation-ready Expert Advisors and TradingView strategies built with **Grow Algo**. Every script is structured before coding and tested for zero compile errors.

* **Build your own EA or Pine Script strategy:** [@growalgobot](https://t.me/growalgobot) (Telegram)
* **Weekly free releases & updates:** [@growalgo_freebot](https://t.me/growalgo_freebot) (Telegram Channel)

---

## Available Bots

| Strategy | Platforms | Files |
| :--- | :--- | :--- |
| **Grow Range Breakout Lite** — Intraday range breakout with session filtering and clean risk rules | MT5, TradingView | [Open folder →](./Grow-Range-Breakout-Lite) |
| **DualRegimePA_GrowAlgo** — Dual-regime Price Action strategy adapting to trend and range conditions | MT5, TradingView | [Open folder →](./Dual-Regime-PA) |
| **Range Volume Breakout_GrowAlgo** — Consolidation, Volume Profile (POC) & breakout/fakeout indicator with Fibonacci targets | MT5, TradingView | [Open folder →](./Range-Volume-Breakout_GrowAlgo) |
| **SMCFVGSweep_GrowAlgo** — Multi-timeframe Smart Money (SMC) strategy with HTF BOS/CHoCH, dynamic FVG mitigation, liquidity sweeps, Killzones & 1-to-1 MT5/TV logic | MT5, TradingView | [Open folder →](./SMCFVGSweep_GrowAlgo) |
---

## How These Scripts Are Built

Instead of dumping raw prompts into an LLM and hoping it compiles, every bot here goes through a two-step workflow inside [@growalgobot](https://t.me/growalgobot):

1. **Architect stage:** Turns a raw trading idea into a strict technical specification (entries, invalidations, risk sizing, edge cases, session filters).
2. **Code generation:** Outputs clean, ready-to-compile MQL4, MQL5, or Pine Script files directly from the approved spec.

## Disclaimer

All scripts in this repository are provided strictly for educational and testing purposes. Always verify logic and run backtests/forward tests on a demo account before risking live capital.
