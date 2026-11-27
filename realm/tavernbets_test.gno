// Tests for Tavern Bets. Internal functions take explicit caller/amount/time
// parameters so every rule is testable without chain hooks. Tests share the
// realm's global state, so each test creates its own market and uses the
// returned id instead of assuming absolute ids.
package tavernbets

import (
	"strconv"
	"strings"
	"testing"
)

// Fixed test actors (real bech32 addresses taken from Gno docs examples).
var (
	alice = address("g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5")
	bob   = address("g1y0n2geu0rmdrm9u30c5fmk3ykkl2enw9n9yr2k")
	carol = address("g1leu8d2vsplhehcfkjg50mwgdpxdkt8tztu95wr")
)

// now is a fixed "current time" for tests (unix seconds).
const now = int64(1_800_000_000)

const day = int64(86400)

// mustPanic fails the test unless f panics.
func mustPanic(t *testing.T, f func()) {
	t.Helper()
	defer func() {
		if r := recover(); r == nil {
			t.Fatal("expected panic, got none")
		}
	}()
	f()
}

func TestCreateMarket(t *testing.T) {
	id := createMarket(alice, "Will the tavern be full tonight?", now+day, now)
	if id < 1 {
		t.Fatalf("expected a positive market id, got %d", id)
	}
	m := mustMarket(id)
	if m.Question != "Will the tavern be full tonight?" {
		t.Fatalf("wrong question stored: %q", m.Question)
	}
	if m.Creator != alice {
		t.Fatalf("wrong creator stored: %v", m.Creator)
	}
	if m.Deadline != now+day {
		t.Fatalf("wrong deadline stored: %d", m.Deadline)
	}
	if m.Resolved || m.YesPool != 0 || m.NoPool != 0 {
		t.Fatal("new market must be unresolved with empty pools")
	}
}

func TestCreateMarketInvalid(t *testing.T) {
	mustPanic(t, func() { createMarket(alice, "", now+day, now) })
	mustPanic(t, func() { createMarket(alice, "Q?", now, now) })
	mustPanic(t, func() { createMarket(alice, "Q?", now-day, now) })
}

func TestBetBothSides(t *testing.T) {
	id := createMarket(alice, "Will it rain tomorrow?", now+day, now)
	placeBet(alice, id, true, 100, now)
	placeBet(bob, id, false, 300, now)
	placeBet(alice, id, true, 50, now)
	m := mustMarket(id)
	if m.YesPool != 150 {
		t.Fatalf("YES pool = %d, want 150", m.YesPool)
	}
	if m.NoPool != 300 {
		t.Fatalf("NO pool = %d, want 300", m.NoPool)
	}
	if len(m.YesBets) != 2 || len(m.NoBets) != 1 {
		t.Fatalf("bet counts wrong: YES %d, NO %d", len(m.YesBets), len(m.NoBets))
	}
}

func TestBetInvalid(t *testing.T) {
	id := createMarket(alice, "Bet validation?", now+day, now)
	mustPanic(t, func() { placeBet(alice, id, true, 0, now) })
	mustPanic(t, func() { placeBet(alice, id, true, -5, now) })
	mustPanic(t, func() { placeBet(alice, 999999, true, 10, now) })
	mustPanic(t, func() { placeBet(alice, id, true, 10, now+day) })
}

func TestResolveBeforeDeadlineFails(t *testing.T) {
	id := createMarket(alice, "Too early?", now+day, now)
	mustPanic(t, func() { resolveMarket(alice, id, true, now) })
	mustPanic(t, func() { resolveMarket(alice, id, true, now+day-1) })
}

func TestResolveByNonCreatorFails(t *testing.T) {
	id := createMarket(alice, "Not yours?", now+day, now)
	mustPanic(t, func() { resolveMarket(bob, id, true, now+day+1) })
	mustPanic(t, func() { resolveMarket(carol, id, false, now+day+1) })
}

func TestDoubleResolveFails(t *testing.T) {
	id := createMarket(alice, "Once only?", now+day, now)
	resolveMarket(alice, id, true, now+day+1)
	mustPanic(t, func() { resolveMarket(alice, id, false, now+day+2) })
}

func TestBetAfterResolveFails(t *testing.T) {
	id := createMarket(alice, "Closed?", now+day, now)
	placeBet(alice, id, true, 100, now)
	resolveMarket(alice, id, true, now+day+1)
	mustPanic(t, func() { placeBet(bob, id, false, 10, now+day+2) })
}

func TestResolveNonexistentFails(t *testing.T) {
	mustPanic(t, func() { resolveMarket(alice, 999999, true, now) })
}

// TestClaimProRataExact checks the payout math with concrete numbers.
// Case 1 (3:1 pool): YES pool 100 (alice), NO pool 300 (bob), YES wins.
// Alice gets 100 + 100*300/100 = 400 ugnot — exactly 4x her stake.
// Case 2 (two winners): YES 100 (alice) + 100 (carol), NO 400 (bob), YES wins.
// Each winner gets 100 + 100*400/200 = 300; total paid 600 = whole pool.
func TestClaimProRataExact(t *testing.T) {
	id1 := createMarket(alice, "3:1 split?", now+day, now)
	placeBet(alice, id1, true, 100, now)
	placeBet(bob, id1, false, 300, now)
	resolveMarket(alice, id1, true, now+day+1)
	payout := claimWinnings(alice, id1)
	if payout != 400 {
		t.Fatalf("case 1: payout = %d, want exactly 400", payout)
	}

	id2 := createMarket(alice, "Two winners?", now+day, now)
	placeBet(alice, id2, true, 100, now)
	placeBet(carol, id2, true, 100, now)
	placeBet(bob, id2, false, 400, now)
	resolveMarket(alice, id2, true, now+day+1)
	if p := claimWinnings(alice, id2); p != 300 {
		t.Fatalf("case 2 alice: payout = %d, want exactly 300", p)
	}
	if p := claimWinnings(carol, id2); p != 300 {
		t.Fatalf("case 2 carol: payout = %d, want exactly 300", p)
	}
}

func TestClaimByLoserFails(t *testing.T) {
	id := createMarket(alice, "Losers get nothing?", now+day, now)
	placeBet(alice, id, true, 100, now)
	placeBet(bob, id, false, 300, now)
	resolveMarket(alice, id, true, now+day+1)
	mustPanic(t, func() { claimWinnings(bob, id) })
}

func TestDoubleClaimFails(t *testing.T) {
	id := createMarket(alice, "Claim once?", now+day, now)
	placeBet(alice, id, true, 100, now)
	placeBet(bob, id, false, 300, now)
	resolveMarket(alice, id, true, now+day+1)
	if p := claimWinnings(alice, id); p != 400 {
		t.Fatalf("first claim = %d, want 400", p)
	}
	mustPanic(t, func() { claimWinnings(alice, id) })
}

func TestClaimBeforeResolveFails(t *testing.T) {
	id := createMarket(alice, "Too soon to claim?", now+day, now)
	placeBet(alice, id, true, 100, now)
	mustPanic(t, func() { claimWinnings(alice, id) })
}

// TestRefundNoWinnersExact covers the locked-funds fix: only YES bets
// exist (alice 100, carol 50), the market resolves NO, so there are no
// winners. Each loser refunds their exact stake; Claim panics for everyone;
// a non-bettor cannot refund.
func TestRefundNoWinnersExact(t *testing.T) {
	id := createMarket(alice, "Nobody bet NO?", now+day, now)
	placeBet(alice, id, true, 100, now)
	placeBet(carol, id, true, 50, now)
	resolveMarket(alice, id, false, now+day+1)
	if r := refundBet(alice, id); r != 100 {
		t.Fatalf("alice refund = %d, want exactly 100", r)
	}
	if r := refundBet(carol, id); r != 50 {
		t.Fatalf("carol refund = %d, want exactly 50", r)
	}
	mustPanic(t, func() { claimWinnings(alice, id) })
	mustPanic(t, func() { claimWinnings(carol, id) })
	mustPanic(t, func() { refundBet(bob, id) })
}

func TestRefundWhenWinnersExistFails(t *testing.T) {
	id := createMarket(alice, "Winners take all?", now+day, now)
	placeBet(alice, id, true, 100, now)
	placeBet(bob, id, false, 300, now)
	resolveMarket(alice, id, true, now+day+1)
	mustPanic(t, func() { refundBet(bob, id) })
	mustPanic(t, func() { refundBet(alice, id) })
}

func TestRefundBeforeResolveFails(t *testing.T) {
	id := createMarket(alice, "Too soon to refund?", now+day, now)
	placeBet(alice, id, true, 100, now)
	mustPanic(t, func() { refundBet(alice, id) })
}

func TestDoubleRefundFails(t *testing.T) {
	id := createMarket(alice, "Refund once?", now+day, now)
	placeBet(alice, id, true, 100, now)
	resolveMarket(alice, id, false, now+day+1)
	if r := refundBet(alice, id); r != 100 {
		t.Fatalf("first refund = %d, want 100", r)
	}
	mustPanic(t, func() { refundBet(alice, id) })
}

func TestRender(t *testing.T) {
	id := createMarket(alice, "Render shows me?", now+day, now)
	placeBet(alice, id, true, 100, now)
	placeBet(bob, id, false, 300, now)
	// Render is paginated: fetch the page that holds this market.
	page := (id-1)/pageSize + 1
	out := Render("?page=" + strconv.Itoa(page))
	if !strings.Contains(out, "Render shows me?") {
		t.Fatal("Render output is missing the market question")
	}
	if !strings.Contains(out, "#"+strconv.Itoa(id)) {
		t.Fatal("Render output is missing the market id")
	}
	if !strings.Contains(out, "0.000100 GNOT") {
		t.Fatalf("Render output is missing the YES pool amount; got:\n%s", out)
	}
	if !strings.Contains(out, "0.000300 GNOT") {
		t.Fatalf("Render output is missing the NO pool amount; got:\n%s", out)
	}
	if !strings.Contains(out, "open") {
		t.Fatal("Render output should mark the market open")
	}
}

// TestRenderPagination checks the paginated Render: only the requested
// page's markets are emitted, at most pageSize per page, with prev/next
// navigation. Tests share global state, so pages are computed from the
// returned ids, never assumed absolute.
func TestRenderPagination(t *testing.T) {
	ids := make([]int, 0, 25)
	for i := 1; i <= 25; i++ {
		q := "Paginate market " + strconv.Itoa(i)
		ids = append(ids, createMarket(alice, q, now+day, now))
	}
	firstPage := (ids[0]-1)/pageSize + 1
	lastPage := (ids[24]-1)/pageSize + 1
	if lastPage <= firstPage {
		t.Fatalf("25 markets must span more than one page, got pages %d..%d", firstPage, lastPage)
	}
	totalPages := (len(markets) + pageSize - 1) / pageSize

	// First page of the batch: holds the first new market, not the last.
	out := Render("?page=" + strconv.Itoa(firstPage))
	if !strings.Contains(out, "## #"+strconv.Itoa(ids[0])+" — Paginate market 1") {
		t.Fatal("first batch page is missing the first new market")
	}
	if strings.Contains(out, "## #"+strconv.Itoa(ids[24])+" — Paginate market 25") {
		t.Fatal("first batch page must not contain the last new market")
	}
	if n := strings.Count(out, "## #"); n != pageSize {
		t.Fatalf("first batch page renders %d markets, want exactly %d", n, pageSize)
	}
	if !strings.Contains(out, "Page "+strconv.Itoa(firstPage)+" of "+strconv.Itoa(totalPages)) {
		t.Fatalf("missing page indicator on first batch page; got:\n%s", out)
	}

	// A middle page is full (exactly pageSize markets) and has both links.
	midPage := firstPage + 1
	out = Render("?page=" + strconv.Itoa(midPage))
	if n := strings.Count(out, "## #"); n != pageSize {
		t.Fatalf("middle page renders %d markets, want exactly %d", n, pageSize)
	}
	if !strings.Contains(out, "[« Prev](?page="+strconv.Itoa(midPage-1)+")") {
		t.Fatal("middle page is missing the Prev link")
	}
	if !strings.Contains(out, "[Next »](?page="+strconv.Itoa(midPage+1)+")") {
		t.Fatal("middle page is missing the Next link")
	}

	// Default path (no page) is page 1, with no Prev link.
	out = Render("")
	if !strings.Contains(out, "Page 1 of "+strconv.Itoa(totalPages)) {
		t.Fatalf("default Render must be page 1; got:\n%s", out)
	}
	if strings.Contains(out, "« Prev") {
		t.Fatal("page 1 must not offer a Prev link")
	}

	// Last page of the whole collection: holds the last new market and
	// offers no Next link.
	out = Render("?page=" + strconv.Itoa(lastPage))
	if !strings.Contains(out, "## #"+strconv.Itoa(ids[24])+" — Paginate market 25") {
		t.Fatal("last page is missing the last new market")
	}
	if strings.Contains(out, "Next »") {
		t.Fatal("last page must not offer a Next link")
	}
}

// TestRenderPageBounds checks that out-of-range and malformed page
// requests clamp to the nearest valid page instead of panicking or
// rendering nothing.
func TestRenderPageBounds(t *testing.T) {
	totalPages := (len(markets) + pageSize - 1) / pageSize
	if totalPages < 2 {
		t.Fatal("need at least 2 pages of markets for this test")
	}

	// Page 0 clamps to page 1.
	out := Render("?page=0")
	if !strings.Contains(out, "Page 1 of "+strconv.Itoa(totalPages)) {
		t.Fatalf("page 0 must clamp to page 1; got:\n%s", out)
	}
	// Negative page clamps to page 1.
	out = Render("?page=-3")
	if !strings.Contains(out, "Page 1 of "+strconv.Itoa(totalPages)) {
		t.Fatalf("negative page must clamp to page 1; got:\n%s", out)
	}
	// Non-numeric page means page 1.
	out = Render("?page=abc")
	if !strings.Contains(out, "Page 1 of "+strconv.Itoa(totalPages)) {
		t.Fatalf("non-numeric page must mean page 1; got:\n%s", out)
	}
	// A page past the end clamps to the last page.
	out = Render("?page=99999")
	if !strings.Contains(out, "Page "+strconv.Itoa(totalPages)+" of "+strconv.Itoa(totalPages)) {
		t.Fatalf("oversized page must clamp to the last page; got:\n%s", out)
	}
	// A trailing numeric path segment also selects a page.
	out = Render("/2")
	if !strings.Contains(out, "Page 2 of "+strconv.Itoa(totalPages)) {
		t.Fatalf("path segment /2 must select page 2; got:\n%s", out)
	}
}

// TestRenderQuestionTruncated checks the 80-rune display cap and the
// inline-slot escaping of market questions: long questions are cut with
// "…", newlines are folded away, and markdown in the question cannot
// open headings or links.
func TestRenderQuestionTruncated(t *testing.T) {
	// A 120-rune question is cut to 80 runes plus an ellipsis.
	longQ := strings.Repeat("Q", 120)
	id := createMarket(alice, longQ, now+day, now)
	page := (id-1)/pageSize + 1
	out := Render("?page=" + strconv.Itoa(page))
	if strings.Contains(out, longQ) {
		t.Fatal("Render output must not contain the full 120-rune question")
	}
	want := strings.Repeat("Q", maxQuestionLen) + "…"
	if !strings.Contains(out, want) {
		t.Fatalf("Render output must contain the truncated question %q; got:\n%s", want, out)
	}

	// A short question renders in full, with no ellipsis.
	shortID := createMarket(alice, "Short?", now+day, now)
	shortPage := (shortID-1)/pageSize + 1
	out = Render("?page=" + strconv.Itoa(shortPage))
	if !strings.Contains(out, "Short?") {
		t.Fatal("Render output is missing the short question")
	}

	// A hostile question cannot inject a heading or a link: newlines
	// fold to spaces and markdown punctuation is escaped.
	hostile := "first line\n## FAKE HEADING\n[click](http://evil.example)"
	hid := createMarket(alice, hostile, now+day, now)
	hpage := (hid-1)/pageSize + 1
	out = Render("?page=" + strconv.Itoa(hpage))
	if strings.Contains(out, "## FAKE HEADING") {
		t.Fatal("Render output must not contain an injected heading")
	}
	if strings.Contains(out, "[click](http://evil.example)") {
		t.Fatal("Render output must not contain an injected link")
	}
	if !strings.Contains(out, "first line") {
		t.Fatal("Render output is missing the folded first line")
	}
}
