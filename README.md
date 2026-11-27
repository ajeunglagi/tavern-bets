# Tavern Bets — frontend statis (GitHub Pages)

Satu file, tanpa build step, tanpa dependensi eksternal: `index.html` (HTML +
CSS + JS inline). Siap dijatuhkan ke repo publik apa adanya.

## Data live — cara kerjanya

- Saat dibuka, halaman memanggil RPC Onyx langsung dari browser:
  `GET https://rpc.onyx.testnets.gno.land:443/abci_query?path="vm/qrender"&data=0x<hex("gno.land/r/g1f32nmr66mmu8yu3kty2z9y9pvsmwtymx7yz595/tavernbets:/")>`
  lalu mem-parse markdown `Render` dari realm (pertanyaan, pool IYA/TIDAK,
  jumlah taruhan, tenggat, status). Auto-refresh tiap 60 detik + tombol Refresh.
- **CORS sudah diverifikasi**: RPC mengembalikan `access-control-allow-origin: *`
  (cek 27 Nov 2026), jadi fetch dari GitHub Pages diizinkan. gnoweb sendiri
  TIDAK mengirim header CORS — karena itu halaman ini TIDAK fetch gnoweb.
- Kalau fetch live gagal (RPC down / offline), halaman menampilkan **snapshot**
  (state chain asli, bukan data karangan) dengan banner kuning yang jelas
  menyebut tanggal snapshot + link ke gnoweb. Snapshot saat ini:
  27 Nov 2026 03:40 UTC — 2 market TEST (keduanya sudah resolve; lihat laporan
  flow test 27 Nov). Jangan edit isi snapshot manual — regenerate (di bawah).
- Catatan: realm yang live saat ini adalah deploy AWAL (sebelum fix pagination),
  jadi `Render`-nya mengembalikan SEMUA market dalam satu panggilan, tanpa
  footer "Page N of M". Parser di halaman ini tetap menangani footer itu kalau
  nanti fix pagination di-deploy (akan fetch halaman berikut otomatis).

## Tombol — semuanya lewat wallet Adena (tanpa gnoweb)

- **Connect Adena Wallet** (header) — menghubungkan ekstensi Adena, paksa
  jaringan Onyx testnet (`onyx-1`), menampilkan alamat + Disconnect +
  input jumlah taruhan (default 1 GNOT).
- **IYA / TIDAK** (market terbuka) — kalau wallet terhubung, kirim taruhan
  langsung via `adena.DoContract` (`Bet`, `marketID`, `yes`, gas
  `-gas-fee 10000ugnot -gas-wanted 4000000`); kalau belum terhubung, tombol
  memicu connect wallet (bukan link ke mana pun).
- **Klaim kemenangan / Refund taruhan** (market selesai) — sama, via
  `DoContract` (`Claim` / `Refund`, tanpa `send`, gas yang sama).
- **Buat market baru** — membuka form (pertanyaan + durasi menit), kirim via
  `DoContract` (`CreateMarket`, `question`, `durationMinutes`, gas
  `-gas-fee 20000ugnot -gas-wanted 6000000`); tanpa wallet, tombol memicu
  connect wallet.
- Di bawah tiap market terbuka ada `<details>` berisi perintah `gnokey maketx
  call` lengkap (flag gas terverifikasi dari flow test 27 Nov, contoh
  taruhan 1 GNOT). Tidak ada lagi link ke gnoweb di halaman ini (dihapus
  27 Nov 2026 atas permintaan Ayah — alur sepenuhnya lewat wallet Adena).

## Cara publish (butuh sign-in Ayah — gh CLI belum login di VM ini)

1. Buat repo publik di GitHub (mis. `ajeunglagi/tavern-bets`).
2. Salin isi folder ini (`index.html` + README ini) ke root repo.
   Catatan: jangan menaruh file kunci/password/mnemonic apa pun di repo —
   folder ini sudah di-grep dan bersih.
3. GitHub → Settings → Pages → Deploy from branch → pilih branch + `/ (root)`.
4. URL jadi: `https://ajeunglagi.github.io/tavern-bets/` — pakai ini sebagai
   link frontend di submisi DoraHacks (di samping link live realm gnoweb).
5. Setelah repo publik + Pages hidup, langkah berikut: video demo → submisi
   DoraHacks (butuh persetujuan Ayah untuk teks + link final).

## Regenerate snapshot

Jalankan (dari VM, butuh akses RPC):

```bash
python3 - <<'EOF'
import urllib.request, json, base64, re
from datetime import datetime, timezone
PKG="gno.land/r/g1f32nmr66mmu8yu3kty2z9y9pvsmwtymx7yz595/tavernbets"
url="https://rpc.onyx.testnets.gno.land:443/abci_query?path=%22vm%2Fqrender%22&data=0x"+(PKG+":/").encode().hex()
d=json.load(urllib.request.urlopen(url, timeout=25))
md=base64.b64decode(d['result']['response']['ResponseBase']['Data']).decode()
# parse dengan aturan yang sama seperti parseRender() di index.html,
# lalu ganti nilai SNAPSHOT di index.html (jangan edit market manual).
print(md)
EOF
```

## Verifikasi yang sudah dijalankan (27 Nov 2026)

(Catatan: cek link gnoweb / `$help` / `$source` di bawah ini adalah riwayat
sebelum link-link itu dihapus dari halaman pada 27 Nov 2026 — halaman saat
ini tidak punya link gnoweb; alur sepenuhnya lewat wallet Adena.)

- CORS RPC: `access-control-allow-origin: *` pada GET /status dengan header
  Origin (curl). gnoweb: tanpa header CORS.
- `vm/qrender` via curl: mengembalikan markdown Render asli (2 market TEST).
- Prefilled `$help` link: fetch `...$help&func=Bet&marketID=1&yes=true`
  → input form membawa `value="1"` dan `value="true"` (terverifikasi di HTML).
- Node (v24) test harness atas script ASLI index.html:
  - fetch URL persis URL qrender yang benar;
  - parser JS == parser Python atas markdown live yang sama (2 market, semua
    field cocok);
  - render DOM: pertanyaan + status + link Claim #1 / Refund #2 terisi;
  - market terbuka (sintetis): link IYA/TIDAK terisi, pool, countdown
    "Tutup dalam …", blok perintah gnokey;
  - fetch gagal → fallback snapshot berlabel + banner.
- Serve lokal `python3 -m http.server 8901`: HTTP 200, 21.272 byte.
- Semua link keluar dicek hidup: realm gnoweb 200, `$help` 200, `$source` 200,
  prefilled Bet 200, prefilled CreateMarket 200, faucet 200, DoraHacks 200
  (dengan UA browser; curl polos ditolak 405 oleh proteksi mereka),
  RPC /status 200. qrender live masih 2 market.
- Grep: tidak ada mnemonic / private key / password / seed phrase di folder
  ini; tidak ada teks lorem/placeholder/TODO.

## Bahasa (EN / RU / ZH) + market lama disembunyikan (27 Nov 2026)

- UI default bahasa Inggris; pengunjung bisa ganti lewat tombol EN | RU | 中文
  di header. Pilihan tersimpan di localStorage kunci `tavernbets-lang`,
  atribut `<html lang>` ikut berubah. Semua string UI ada di kamus
  `STRINGS = { en, ru, zh }` (44 kunci, sama persis di ketiga bahasa) dan
  `applyLang()` yang menerapkannya; string dinamis (kartu market, countdown,
  status bar, banner snapshot) ikut ke-render ulang saat bahasa diganti.
  Tambah bahasa baru = tambah satu entri ke `STRINGS` dengan kunci yang sama.
- Pertanyaan market TIDAK diterjemahkan — itu konten user dari chain, tampil
  apa adanya. Placeholder perintah gnokey tetap `<YOUR_ADDRESS>` di semua bahasa.
- Aturan jamak jumlah taruhan: EN 1 bet / n bets; RU declension
  (1 ставка, 2–4 ставки, 5+ ставок, 11–14 → ставок); ZH satu bentuk " 注".
- Market lama #1 dan #2 (TEST Sukabumi / Jakarta) DISEMBUNYIKAN dari tampilan
  atas permintaan Ayah (27 Nov 2026) — tetap ada di chain. Caranya:
  konstanta `HIDDEN_IDS = [1, 2]`; `renderMarkets` memfilter mereka SEBELUM
  render dan SEBELUM menghitung jumlah market, jadi filter berlaku untuk
  jalur live DAN jalur snapshot. Nilai snapshot TIDAK diubah/dihapus.

Verifikasi 27 Nov 2026 (file lokal, belum di-upload ke repo):
- `node --check` script hasil ekstrak: OK.
- Parity kunci: en/ru/zh masing-masing 44 kunci, tanpa yang hilang/lebih;
  template {reason}/{time}/{n} lengkap; 13 kasus declension RU lolos.
- Grep: nol kata Indonesia tersisa di index.html.
- Snapshot tidak berubah: md5 baris `var SNAPSHOT` tetap
  fd5f0b6cc9e81d27bdca7e208767a617.
- jsdom DOM test (34 cek): load default EN, preset RU/ZH via localStorage,
  klik ganti bahasa EN→RU→ZH (tagline, tombol, empty state, `lang`
  attribute, localStorage ikut berubah), render market sintetis #1/#2/#3 —
  hanya #3 tampil, hitungan market tidak termasuk #1/#2; jamak RU
  (1 ставка / 2 ставки) dan ZH (1 注 / 2 注) benar; countdown ikut bahasa.
- Serve lokal `python3 -m http.server`: HTTP 200.
- Catatan: headless Chrome di VM ini tidak bisa dipakai untuk verifikasi DOM
  (binary mentah ditolak policy "Hatch WebGL domain policy", wrapper
  `hatch-chromium-sandbox` jalan tapi `--dump-dom`/`--screenshot` tidak
  menghasilkan output) — karena itu verifikasi render memakai jsdom.
