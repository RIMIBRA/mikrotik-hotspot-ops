# MikroTik Hotspot Ops

RouterOS templates and operational notes for running a paid Wi-Fi hotspot/ticket system on a MikroTik router (hAP ax3 or similar) — captive portal, WAN failover, remote VPN access, and ticket lifecycle management.

## Contents

- [`login.html`](login.html) — self-contained captive portal login page (single ticket-code field, CHAP + PAP compatible).
- [`mikrotik-mode-script.rsc`](mikrotik-mode-script.rsc) — enables the `hotspot`/`scheduler` device-mode gates required before building a hotspot.
- [`rebuild-hotspot.rsc`](rebuild-hotspot.rsc) — base hotspot build: DHCP pool, hotspot server/profile.
- [`rebuild-hotspot-part2.rsc`](rebuild-hotspot-part2.rsc) — NAT masquerade, ticket tier profiles, expiry scheduler, and an example bulk ticket batch (placeholder sequential codes, not real vouchers).
- [`generate_tickets.py`](generate_tickets.py) — generates a new batch of ticket codes, the RouterOS script to bulk-add them, and a print-ready voucher PDF. Standard-library-only Python, no AI/network dependency — see below.
- [`tickets_config.example.json`](tickets_config.example.json) — copy to `tickets_config.json` and edit tier counts/prices/branding before running the generator.
- [`SKILL.md`](SKILL.md) — the full operational playbook (a Claude Code skill file): gotchas, verification steps, and architecture notes learned from running this in production.

## Generating a new ticket batch (no AI needed)

```
copy tickets_config.example.json tickets_config.json
# edit tickets_config.json: tier counts, prices, SSID, business name...
python generate_tickets.py
```

This writes `generated/tickets.rsc` (paste into WebFig: System → Scripts → Run Script), `generated/tickets.html` + `generated/tickets.pdf` (print-ready voucher layout), and `generated/tickets-codes.json` (your private record of which code belongs to which tier). PDF rendering uses Microsoft Edge's built-in headless printing (ships with Windows) — if Edge isn't found, open `tickets.html` in any browser and print to PDF manually.

## Not included

Real ticket codes, voucher PDFs, the regeneration scripts that reference live codes, and anything under `generated/` or your real `tickets_config.json` are deployment-specific secrets and are excluded from this repo (see `.gitignore`). The included `.rsc` scripts use placeholder sequential codes as an example only — generate real codes with `generate_tickets.py` (random-letter scheme, see `SKILL.md`) and keep them out of version control.

RouterOS firmware/Netinstall binaries are also excluded — fetch those directly from [mikrotik.com](https://mikrotik.com/download).
