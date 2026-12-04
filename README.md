# MikroTik Hotspot Ops

RouterOS templates and operational notes for running a paid Wi-Fi hotspot/ticket system on a MikroTik router (hAP ax3 or similar) — captive portal, WAN failover, remote VPN access, and ticket lifecycle management.

## Contents

- [`login.html`](login.html) — self-contained captive portal login page (single ticket-code field, CHAP + PAP compatible).
- [`mikrotik-mode-script.rsc`](mikrotik-mode-script.rsc) — enables the `hotspot`/`scheduler` device-mode gates required before building a hotspot.
- [`rebuild-hotspot.rsc`](rebuild-hotspot.rsc) — base hotspot build: DHCP pool, hotspot server/profile.
- [`rebuild-hotspot-part2.rsc`](rebuild-hotspot-part2.rsc) — NAT masquerade, ticket tier profiles, expiry scheduler, and an example bulk ticket batch (placeholder sequential codes, not real vouchers).
- [`SKILL.md`](SKILL.md) — the full operational playbook (a Claude Code skill file): gotchas, verification steps, and architecture notes learned from running this in production.

## Not included

Real ticket codes, voucher PDFs, and the regeneration scripts that reference live codes are deployment-specific secrets and are excluded from this repo (see `.gitignore`). The included `.rsc` scripts use placeholder sequential codes as an example only — generate real codes per the random-letter scheme described in `SKILL.md` and keep them out of version control.

RouterOS firmware/Netinstall binaries are also excluded — fetch those directly from [mikrotik.com](https://mikrotik.com/download).
