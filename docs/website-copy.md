# eCash.com Wallet — website copy

> Draft marketing copy for the website. Plain-language, benefit-first. Pick and trim per section;
> headline options are given where a choice helps. Not final legal/store copy.

---

## Hero

**Headline options**
- The wallet for eCash. Yours from the first coin.
- Hold, send, and receive eCash — right from your phone.
- Your eCash. Your keys. Your phone.

**Subhead**
A fast, private mobile wallet for eCash. Set it up in under a minute, and you're the only one who ever holds your keys.

**Primary buttons:** Download for iPhone · Download for Android
**Under the buttons:** Free and open source. No account, no email, no tracking.

---

## Why people choose it

### You hold the keys
Your recovery phrase and coins live on your device and nowhere else. We can't see your balance, freeze your funds, or move them. That's the whole point of a self-custody wallet — you're in control, always.

### Ready in a minute
Create a wallet, jot down your recovery phrase, and you're done. Sending and receiving feel as easy as any payment app — because they should.

### Private by default
No sign-up. No email. No analytics following you around. The wallet talks to the network to do its job and keeps your business your business.

### Beautiful on both phones
Built natively for iPhone and Android, so it feels right at home on either one — quick, clean, and easy on the eyes in light or dark mode.

---

## Features

### Send and receive
Scan a QR code or paste an address, pick how fast you want it to go, review everything on one clear screen, and send. Receiving is just as simple — show your QR code or share your address in a tap.

### Multiple wallets, one app
Keep separate wallets for separate things — everyday spending, long-term savings, a wallet you share with family. Each one stands on its own, with its own recovery phrase. Switch between them instantly.

### Your history, clearly
Every transaction in a tidy timeline: what came in, what went out, when it confirmed, and where it went. Tap any one for the full details or to view it on a block explorer.

### Fees you understand
Choose slow, normal, or fast before you send, and always see the total before you confirm. No surprises, no guesswork.

### Live prices
See what your balance is worth in US dollars, updated as you go.

<!-- Copy note (2026-11-10): the eCash (ECX) price comes from eCash.com's own price API and is USD
     only (`EcashPriceProvider`); a Bitcoin wallet can pick USD / EUR / GBP / JPY (`FiatCurrency`).
     Don't promise "local currency" for ECX. -->


---

## Security you can feel

### Lock it down
Protect the app with Face ID, fingerprint, or your passcode — on open, and again right before you send. Step away and it quietly locks itself.

### Your recovery phrase, done right
When you back up, the wallet walks you through saving your phrase and then checks that you got it down correctly. It even warns you about the common scams that try to trick people out of it.

### Nothing to leak
Your private keys are only ever unlocked for the single moment it takes to sign a payment, then locked away again. They're never stored in the open and never leave your phone.

### Built on proven foundations
The wallet's core is powered by the same battle-tested open-source engine trusted across the Bitcoin world — not something we hand-rolled.

---

## Know exactly what you're holding

Testing something out, or moving real value? The wallet always tells you which network you're on with a clear, color-coded badge on every screen that touches money. Real coins and practice coins never get confused — a small thing that saves real headaches.

**Just trying it out?** Switch any wallet to L2L Signet and grab free test coins from the built-in faucet — play money with no real value, perfect for learning the ropes before you hold the real thing.

<!-- Copy note (2026-11-10): there is no separate "practice wallet" — a wallet is a seed and the
     network is switched inside it (eCash mainnet / Bitcoin / L2L Signet). The faucet exists only on
     L2L Signet (`FaucetRegistry`). -->


---

## CoinNews — the community feed, on the coin itself

eCash has a built-in bulletin board that lives right on the network. Read what people are posting, follow the topics you care about, weigh in with comments and votes, or share news yourself. It's a town square that no one can quietly switch off — because it's part of the coin, not a company's server.

*(Optional feature — highlight if you want to lead with community.)*

<!-- Copy note (2026-12-15): CoinNews is NOT live on eCash mainnet yet — there is no bundled indexer
     (`CoinNewsEndpointRegistry`) and the live `dev.ecash.com/config` publishes `coinnews: {url: null}`.
     Today it works on L2L Signet only. Hold this section, or say "coming to eCash", until an eCash
     mainnet indexer exists. -->

---

## Stay in the loop

Turn on notifications to hear about important updates and announcements straight from the team. We only reach out when it matters — no spam, and never anything about your balance or activity.

---

## Open and honest

The wallet is free and fully open source. Anyone can read the code, check our work, and see exactly how it handles your coins. No black boxes, no hidden fees, no catch.

---

## Get started

1. **Download** the app for iPhone or Android.
2. **Create a wallet** — it takes seconds.
3. **Back up your recovery phrase** and keep it somewhere safe.
4. **Receive your first coins** and you're off.

**Buttons:** Download for iPhone · Download for Android

---

## FAQ

**Do I need an account?**
No. There's no sign-up, no email, nothing to create. Your wallet is generated right on your device.

**Is it really free?**
Yes. The app is free and open source. The only cost of sending is the network fee, which goes to the network — not to us.

**What happens if I lose my phone?**
As long as you've saved your recovery phrase, you can restore your wallet on a new device and pick up right where you left off. That phrase is the master key — keep it safe and never share it.

**Can you access my coins?**
No. We never hold your keys and can't see, move, or freeze your funds. Self-custody means it's all you.

**iPhone or Android?**
Both. The wallet is built natively for each, so you get a first-class experience either way.

---

## Footer taglines (pick one)
- Self-custody eCash, made simple.
- Your coins. Your keys. Your phone.
- The friendly way to hold eCash.
