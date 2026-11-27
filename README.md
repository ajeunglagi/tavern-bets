# Tavern Bets

Mini prediction market on Gno.land — entry for the **Gnome Tavern Hackathon**
(DoraHacks, deadline 18 Dec 2026 08:00 WIB). Solo builder: ajeunglagi.

Anyone can create a yes/no question, anyone can bet test-GNOT on either
side, the market creator resolves the outcome after the deadline, and
winners claim a pro-rata share of the whole pool.

## Try it

- **Frontend:** https://ajeunglagi.github.io/tavern-bets/ (static page, live
  data from the Onyx testnet, IYA/TIDAK buttons link to the gnoweb actions)
- **Live realm (gnoweb):**
  https://onyx.testnets.gno.land/r/g1f32nmr66mmu8yu3kty2z9y9pvsmwtymx7yz595/tavernbets
- **Testnet:** Onyx (`onyx-1`). Faucet: https://faucet.gno.land

## How it works

- **CreateMarket(question, durationMinutes)** — opens a market that resolves
  after `durationMinutes` (1–525600; 1440 = 1 day, 10080 = 1 week). Minutes
  keep the full loop demoable in one session. Returns the market id.
- **Bet(marketID, yes)** — wagers the ugnot attached to the call on YES
  (`yes = true`) or NO (`false`). 1 GNOT = 1,000,000 ugnot.
- **Resolve(marketID, outcome)** — only the market creator, only after the
  deadline, only once. `outcome = true` means YES won.
- **Claim(marketID)** — pays the caller their share and returns the amount
  in ugnot. Payout = stake + stake × losingPool / winningPool (integer math).
- **Refund(marketID)** — returns the caller's full stake when a market
  resolved to a side nobody bet on (no winners at all). Each loser refunds
  their own stake, exact, no rounding. If winners exist, use Claim instead.
- **Render** — the gnoweb page lists the markets. No custom frontend needed
  to use it: gnoweb's Actions tab calls the functions above via the Adena
  wallet or `gnokey`. The static frontend in `index.html` is a friendlier
  view of the same live data.

## Repo layout

- `index.html` — the static frontend (GitHub Pages, no build step).
- `realm/` — the Gno realm: `tavernbets.gno`, `tavernbets_test.gno`,
  `gnomod.toml`, `SCAN_REPORT.md`.

## Version note

The live deployment is the initial version. The repo also contains the
pagination hardening from Discord reviewer feedback (render only the
requested page, 5 markets per page, questions capped at 80 characters) —
verified locally (21 tests pass) and pending redeploy.

## Tests

```bash
export PATH="$HOME/.gno/bin:$PATH"
gno test ./realm/
```

21 tests pass, 0 fail — including the failure cases: resolve before
deadline fails, resolve by non-creator fails, double resolve fails, bet
after resolve fails, claim by a loser fails, double claim fails, and the
claim payout is exactly pro-rata.

## Live flow test (27 Nov 2026, Onyx testnet)

Full loop verified on the live realm: create → bet YES + NO → resolve →
claim paid exactly 2,000,000 ugnot (1 GNOT stake + 1 GNOT pro-rata share),
and a second market resolved to an empty side refunded exactly 1,000,000
ugnot. All balances reconcile to the ugnot.

## Security

Local scan (OpenGrep + Trivy) on the authored code: 0 findings — see
`realm/SCAN_REPORT.md`. The deploy key is a throwaway testnet-only key;
its mnemonic never leaves the deploy machine and never appears in this repo.
