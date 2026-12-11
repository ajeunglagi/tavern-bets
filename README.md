# Tavern Bets

Mini prediction market on Gno.land — entry for the **Gnome Tavern
Hackathon** (DoraHacks, deadline 18 Dec 2026 08:00 WIB). Solo builder:
ajeunglagi.

Anyone can create a yes/no question, anyone can bet test-GNOT on either
side, the market creator resolves the outcome after the deadline, and
winners claim a pro-rata share of the whole pool.

Content rule: market questions do not involve Indonesia — European
countries, crypto, and Donald Trump activities.

## December 2026 refresh

- Markets #1–#8 are on-chain. #1–#3 resolved (market #3, London rain:
  YES won); #4–#5 resolved NO on 11 Dec 2026 — both had 0 bets, so no
  payout was affected. #6–#8 are fresh markets created 11 Dec 2026,
  open until 19–20 Dec 2026, each seeded with 1 GNOT YES + 1 GNOT NO:
  - #6 Will it rain in London on 20 December 2026? — closes 20 Dec 23:58 UTC
  - #7 Will Bitcoin close above $100,000 on 19 December 2026? — closes 19 Dec 23:59 UTC
  - #8 Will Donald Trump mention cryptocurrency in a public speech or post
    before 20 December 2026? — closes 20 Dec 23:59 UTC
- Frontend redesigned 11 Dec 2026 (CSS only): warmer tavern styling,
  same structure, same logic, same Adena-only flow.
- Frontend snapshot refreshed 11 Dec 2026 16:42 UTC (8 markets).
- Status: GPAS passed 29 Nov 2026; package live and enabled on Onyx testnet.

## Try it (testnet)

- Live realm:
  https://onyx.testnets.gno.land/r/g1f32nmr66mmu8yu3kty2z9y9pvsmwtymx7yz595/tavernbets
- Frontend: https://ajeunglagi.github.io/tavern-bets/ — a static single
  file (`index.html`, no build step, no external dependencies). Connect
  the Adena wallet (Onyx testnet) to bet, claim, refund, or create a
  market. The page fetches live market data from the Onyx RPC and falls
  back to a labelled snapshot if the fetch fails.
- UI languages: English, Russian, Chinese (EN | RU | 中文 in the header).
- Markets #1 and #2 (early test markets) are hidden from the frontend
  display but remain on-chain.

## How it works

- **CreateMarket(question, durationMinutes)** — opens a market that
  resolves after `durationMinutes` (1–525600; 1440 = 1 day, 10080 = 1
  week). Minutes keep the full loop demoable in one session. Returns the
  market id.
- **Bet(marketID, yes)** — wagers the ugnot attached to the call on YES
  (`yes = true`) or NO (`false`). 1 GNOT = 1,000,000 ugnot.
- **Resolve(marketID, outcome)** — only the market creator, only after the
  deadline, only once. `outcome = true` means YES won.
- **Claim(marketID)** — pays the caller their share and returns the amount
  in ugnot. Payout = stake + stake × losingPool / winningPool (integer math).
- **Refund(marketID)** — returns the caller's full stake when a market
  resolved to a side nobody bet on (no winners at all). Each loser refunds
  their own stake, exact, no rounding. If winners exist, use Claim instead.
- **Render** — the gnoweb page lists every market with pools, deadlines
  and status. No custom frontend needed: gnoweb's Actions tab calls the
  functions above via the Adena wallet or `gnokey`.

Rules enforced on-chain (all covered by tests): no empty questions, no
deadline in the past, no bets after the deadline or after resolve, only the
creator resolves, one resolve only, one claim per winner, losers cannot
claim, refunds only when there are no winners and only once per loser.

Gas used by the frontend (verified in live flow tests): Bet / Claim /
Refund `-gas-fee 10000ugnot -gas-wanted 4000000` (a 1 GNOT bet also
attaches `-send 1000000ugnot`); CreateMarket
`-gas-fee 20000ugnot -gas-wanted 6000000`.

## Run the tests

```bash
export PATH="$HOME/.gno/bin:$PATH" GNOROOT="$HOME/.gno/src"
gno test ./...
```

18 tests, 0 skipped (deployed version). Includes the failure cases:
resolve before deadline, resolve by non-creator, double resolve, bet
after resolve, claim by a loser, double claim, claim before resolve —
and exact pro-rata math (a 3:1 pool split pays exactly 4x the winner's
stake; two winners split the pool exactly). Refund tests: no-winner
refund pays the exact stake back to each loser, refund fails when
winners exist, refund fails before resolve, double refund fails.

Note: a local pagination improvement (Render 5 markets per page,
question truncation) exists in the builder's workspace but was never
deployed. The `realm/` directory in this repo ships the exact code
deployed on-chain, so the repo matches the chain.

## Run locally (gnodev)

```bash
export PATH="$HOME/.gno/bin:$PATH" GNOROOT="$HOME/.gno/src"
gnodev
```

Open http://localhost:8888 — the realm is deployed to the local devnet
automatically. Use the Actions tab or `gnokey maketx call` against the
local node (`-remote 127.0.0.1:26657`).

## Testnet

Deployed on Onyx testnet (chain `onyx-1`):

`gno.land/r/g1f32nmr66mmu8yu3kty2z9y9pvsmwtymx7yz595/tavernbets`

Deploy tx `MqfbQmqSOQ0/cqAPr6ENqk+OC+O+hPX6JZX+LQ4M5L4=` committed at
height 1,393,858. GPAS verdict: passed 29 Nov 2026; package live and
enabled.

Deploy command (run from the `realm/` directory):

```bash
export PATH="$HOME/.gno/bin:$PATH" GNOROOT="$HOME/.gno/src"
gnokey maketx addpkg -pkgpath "gno.land/r/g1f32nmr66mmu8yu3kty2z9y9pvsmwtymx7yz595/tavernbets" \
  -pkgdir . -gas-fee 5000ugnot -gas-wanted 5000000 \
  -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 dev
```

Deploy uses a throwaway testnet-only dev key (`dev` in the local
keybase). It holds no real money, is never used on mainnet, and its
recovery phrase never leaves the builder's machine and never appears in
any file, message, or report. No key, password, or recovery phrase is
stored in this repo.

## Mainnet readiness

The realm is ready to deploy to mainnet with the same key if the
organizers provide deployment-fee GNOT. No mainnet deployment has been
made. (Per the 11 Dec 2026 "Mainnet Deployment Required" notice, a
mainnet deploy is required for judging eligibility; the builder will
deploy if batch-2 fee GNOT is provided.)

## Known limitations

- Integer division leaves rounding dust (at most a few ugnot per claim)
  in the realm. Refunds are exact (full stake back), so they leave no dust.
- Deadlines use block time (`time.Now()`), so they resolve in whole
  minutes from creation.
