---
name: mikrotik-hotspot-ops
description: Operate, debug and extend a MikroTik RouterOS Wi-Fi hotspot/ticket system via WebFig/WinBox — captive portal pages, WAN DHCP-to-static conversion, remote WireGuard VPN access, bulk ticket management, voucher PDFs. Use whenever Rim is configuring, troubleshooting, or deploying a MikroTik router (hAP ax3 or similar) as a paid Wi-Fi hotspot for a client business.
---

# MikroTik hotspot/ticket system — operational playbook

Distilled from building and debugging the ULRICH MULTI-SERVICE hotspot (hAP ax3, RouterOS 7.20.8, WebFig at `http://<router-ip>/webfig/`). Every lesson below was learned the hard way — follow them from the start instead of rediscovering them.

## Ground rule: never trust the UI that made the change — verify independently

This is the single biggest recurring failure mode on this device: WebFig (and sometimes WinBox) can report success — a new filename, a "Saved" confirmation, a green toggle — while the router's actual state didn't change. Always confirm through a *different* channel than the one you used to make the change:

| You changed... | Don't trust... | Verify via... |
|---|---|---|
| A hotspot HTML file's name/content | WebFig Files list showing the new name/size | FTP (`ftp://<router-ip>` in Explorer) listing the real filesystem, or a real phone loading the page |
| Captive portal / login page behavior | Fetching `/login`, `/status`, `/hotspot/*.html` from the admin PC | A real phone/non-IP-bound device connected to the Wi-Fi |
| A VPN tunnel | The WireGuard app's own "Connected" badge | Last-handshake timestamp + nonzero Rx/Tx **on the router's own Peers list**, cross-checked against the phone app |
| A WAN interface (DHCP→static, enabling/disabling) | Assuming the admin browser tab will keep working | Confirming Tx/Rx counters keep moving and WebFig stays reachable at *each* intermediate step |

## Editing hotspot HTML files: use FTP, not WebFig's file-rename dance

WebFig's Files section has **no "edit contents" option for an existing file** — only "New → Text File" exposes a Contents textarea. The documented workaround (create `foo-new.html`, delete the old one, rename via the File Name field + **Apply**) **does not reliably commit on the real filesystem**, regardless of Safe Mode state — confirmed multiple times: WebFig would show the renamed file in its own list, even survive a few page views, then the real file was still the old name (or reverted) when checked over FTP.

**Do this instead:**
1. Connect via FTP: Windows Explorer address bar → `ftp://<router-ip>` → log in with the same admin credentials as WinBox/WebFig.
2. Drag the target file to the Desktop, edit with Notepad (or any editor), drag it back to overwrite — or rename/create directly in the FTP window.
3. Only use WebFig's Files list afterward to *sanity-check* size/date, never as proof the edit persisted. Confirm the real result on a phone.

## Safe Mode / "Guardrail" toggle — always turn it off first

Top-right toggle in WebFig (confusingly also labeled "Guardrail" in some v7.20 builds). While on, config/file changes are held as a pending transaction that **silently rolls back to the pre-Safe-Mode state** if the session disconnects — including just navigating the tab away and back. The accessible name unhelpfully always reads "on"; verify the actual grey/colored state with a screenshot, not the ARIA label.
- Turn it off at the start of any session doing real changes.
- Prefer the left-side feature menu or Ctrl+K search to move between WebFig sections. Changing the URL hash directly forces a full reconnect ("Connecting…"), which is itself a disconnect event that can trigger a Safe Mode rollback if it's still on.
- Note: on this device, the *actual* recurring cause of files reverting turned out to be the FTP issue above, not Safe Mode — but leaving Safe Mode on for days is still a real independent risk and not worth leaving enabled.

## The admin/testing PC cannot test the hotspot at all

If the admin PC has an IP binding of type **bypassed** (needed so WebFig itself doesn't get captured once the hotspot is live), it will return a plain 404 for **every** hotspot path (`/login`, `/status`, `/alogin`, `/hotspot/*.html`) regardless of real file content or server state. This isn't a caching quirk — direct access from a bypassed host simply doesn't reach the hotspot module the same way.
**Never debug "is the portal broken" from the admin machine.** Always ask for a real phone/laptop that is a normal (non-bypassed) hotspot client on the actual Wi-Fi.

Also add the admin device's own IP binding (type bypassed, by MAC) as the **very first step** after any reset/rebuild, before anything else — otherwise the admin's own WebFig session can get captured/mangled by the portal mid-setup (seen as random save failures / 404s).

## Captive portal architecture — what actually has to exist

- Hotspot server → bound to an interface/pool → references a **Hotspot Server Profile** (`html-directory`, Login By methods — Cookie + HTTP PAP is a safe default, DNS Name field, etc.).
- `/login`, `/status`, `/logout`, `/alogin` are special aliases resolved by the hotspot module against files in the profile's `html-directory` — distinct from literal static-file serving (e.g. `/hotspot/test123.html` is just the general web server).
- **The automatic redirect (visiting any external HTTP site while unauthenticated) needs its own template: `redirect.html`.** If it's missing, the NAT `hs-unauth` chain can be intercepting traffic perfectly correctly (confirmed via rising packet counters on the redirect rule) and you'll still get a plain 404 — because RouterOS has nothing to serve on the ephemeral internal redirect port it uses for this. Minimal working content:
  ```html
  <html>
  <head>
  <meta http-equiv="refresh" content="0; url=$(link-login-only)">
  </head>
  <body>
  </body>
  </html>
  ```
- Some units ship with an **empty `skins` directory** (the stock-template fallback) — "Reset HTML" may not work either. If so there is no native fallback; the hand-written pages in your custom `html-directory` are the only ones that exist, ever.
- Expect an inherent limitation: modern phone browsers try HTTPS-first even for plain-HTTP test sites, which a certificate-less hotspot can never properly intercept (security warning first) — not fixable without a real SSL cert, don't chase it. Direct `/login` access always works as the reliable fallback (put it on a sign at the venue).
- `/ip hotspot user print` will always show one extra **`* - default`** entry beyond your real tickets — RouterOS's own built-in template for trial users (used by `$(if trial=='yes')` on the login page). Not a bug, not a duplicate ticket, nothing to clean up.

## Initial setup from scratch (new router / factory reset) — click-by-click

### Step 0: first power-on, default password, Quick Set

- A factory-default hAP ax3 already has the LAN/bridge side configured with the standard MikroTik default address **`192.168.88.1`**, DHCP server included — so from a device connected to its default Wi-Fi SSID (or a LAN port), **WebFig works immediately**: just browse to `http://192.168.88.1/webfig/`. No WinBox needed in this case.
- WinBox (and its **Neighbors** tab, which finds the router by MAC over Layer 2) is the fallback for when there's *no* known/reachable IP to browse to — e.g. after a "No Default Configuration" reset (see below), or on a unit that's since been reconfigured onto a different subnet.
- Login box: username `admin`. The password depends on what state the unit is in:
  - A **factory-new** hAP-series unit (most stock sold since ~2021) ships with a **unique default password** — not a blank one. It's **not a sticker on the router body**: it's printed on the small white leaflet/notice packed loose inside the box. Keep that leaflet; it's the only place this password exists. MikroTik switched to this specifically because routers left on the universal blank admin/no-password default were a years-long mass botnet target.
  - If the router has instead been **fully reset** with "No Default Configuration" (see below) at some point, password is blank — and RouterOS's own login screen then **forces a "set new password" step before anything else is reachable**; there's no way to dismiss or defer it.
- Right after login, RouterOS auto-opens the **Quick Set** page (the wizard icon at the very top of the left menu). For this project Quick Set is only used for the Wi-Fi SSID/password in Step 2 below — ignore its "Internet"/WAN section, the manual build further down supersedes it.
- A factory router also ships with a **default configuration already active** (bridge across ether2–5, DHCP client on ether1/WAN, DHCP server + NAT already running on the LAN side, Wi-Fi often already broadcasting an SSID). This conflicts with the from-scratch hotspot build below (duplicate DHCP server, etc.) unless explicitly cleared. To strip it: **System (left menu) → Reset Configuration → tick "No Default Configuration" → Reset Configuration** (button at the bottom of that page). Confirm the prompt; the router reboots with nothing pre-built.

### Step 1: device-mode gates

- `hotspot: yes` and `scheduler: yes` must be enabled under `/system/device-mode` **before anything else** — this is a hardware-mode gate, separate from ordinary config. On some hAP ax3 units this ships **disabled** (`hotspot: no`) and a hotspot server or scheduler job will refuse to create (or its menu won't even appear), with no error that points at the real cause. One-time per device; survives later config resets once set.
- There is no dedicated WinBox/WebFig page for this on hAP-series hardware — it's command-only, and unlocking it requires a **physical power-cycle confirmation**, not just running the command:
  1. Check the current state first: **WinBox → New Terminal** → `/system/device-mode/print`. On an affected unit this shows `hotspot: no`.
  2. Run `/system/device-mode/update hotspot=yes scheduler=yes` → Enter.
  3. **Within the next 5 minutes**, physically remove power from the router — unplug the power cable **at the connector that plugs into the router itself**, not at the wall socket (a soft `/system reboot`, or cutting power anywhere else on the cable, does not count; RouterOS is deliberately requiring someone with physical hands-on access to the device, as proof it isn't a remote attacker flipping this remotely).
  4. Plug it back in and let it fully boot.
  5. Re-run `/system/device-mode/print` — it should now read `hotspot: yes`, `scheduler: yes`. If the 5-minute window was missed, the update doesn't take and you repeat from step 2.
- (WinBox's terminal takes normal typing fine for this; it's specifically *WebFig's* canvas-rendered Terminal that won't accept automated/synthetic keystrokes later on — see "Bulk ticket / hotspot-user edits" below for the workaround when driving WebFig instead of typing by hand.)

### Step 2: Quick Set Wi-Fi

- **Quick Set** (top of left menu) → Wi-Fi section → set a real WPA2 password, don't leave it open. A password-less SSID has crashed the radio on at least one unit here — the trigger was removing the password, not the SSID name itself, so renaming the SSID later is safe.
- Still on the Quick Set page: find its DHCP Server toggle for the LAN/Wi-Fi side and **disable it** — the manual hotspot build in Step 4 adds its own IP pool and DHCP server, and the two fight over the same clients if both are on.

### Step 3: admin IP binding — do this before touching anything else below

- **IP → Hotspot → IP Bindings tab → blue "+" (Add New)** → `Type: bypassed`, `MAC Address: <admin PC's own Wi-Fi/LAN MAC>`, `Comment: admin PC - never captured` → OK.
- Skip this first and the admin's own WebFig/WinBox session can get captured/mangled by the portal partway through the rest of the build (shows up as random save failures or unexplained 404s on the very page you're configuring from).

### Step 4: build order for everything else

Each arrow below is its own WebFig/WinBox menu, in the order that avoids dependency errors:

1. **IP → Pool → "+"** → name e.g. `hs-pool`, `Addresses: 192.168.88.10-192.168.88.254` → OK.
2. **IP → Hotspot → Servers tab → "+"** (or the **Hotspot Setup** button for the guided wizard) → bind to the LAN/bridge interface, `Address Pool: hs-pool`.
3. **IP → Hotspot → Server Profiles tab** → edit the profile created above → `HTML Directory: hotspot` (or your own folder name), `Login By: Cookie + HTTP PAP` (safe default), `DNS Name:` your captive-portal hostname (e.g. `wifi.ulrich`).
4. **IP → Firewall → NAT tab → "+"** → `Chain: srcnat`, `Action: masquerade`, `Src. Address: 192.168.88.0/24` (the hotspot subnet) → OK. Without this, hotspot clients reach the router but not the internet.
5. Upload the captive-portal pages (`login.html`, `redirect.html`, `status.html`, `logout.html`, `alogin.html`) into that `html-directory` — use **FTP** (`ftp://<router-ip>` in Explorer), not WebFig's Files list, per the "Editing hotspot HTML files" rule above.
6. Ticket profiles and the expiry scheduler — **IP → Hotspot → User Profiles tab** for each tier, **System → Scheduler → "+"** for the 15-minute decrement job; see "Ticket tier / validity tracking architecture" below for what each needs to contain.

### Step 5: verify, don't trust, the import

A RouterOS `/import` of a saved `.rsc` rebuild script does **not** reliably stop at a failed line ("such X already exists") — it can be inconsistent about continuing past one. After running one (**System → Scripts**, or **Files → drag the `.rsc` in → right-click → Run Script**, or WinBox terminal `/import file=name.rsc`), always check current state (`/ip hotspot print`, `/ip pool print`, `/ip hotspot user profile print`, etc.) rather than trusting it applied cleanly end to end.

### Step 6: save a recovery copy on the router itself

Once working: WinBox terminal → `/export file=backup-<date>` → confirm via **Files** that `backup-<date>.rsc` now exists on the router's own flash. Don't rely on only having a copy on your laptop — it needs to survive a config reset on a device you may not be physically near later.

## Wi-Fi radio wedging after SSID / security-profile changes (wifiwave2 driver)

**NOT fixed by 7.25.2 — correction to an earlier, premature "RESOLVED" note.** On this hAP ax3, changing live Wi-Fi settings had repeatedly made the radio disappear entirely on 7.20.8, with no recovery except resetting the router. After upgrading to 7.25.2, a combined SSID+password change (both bands, same operation) went fine — which looked like confirmation the driver bug was fixed. It wasn't: later the same day, **removing the WPA2 password (open network) on 7.25.2 reproduced the crash**, and this time it was worse than before — not just the radio/SSID dropping, but the **entire IP stack going unresponsive** (no ping, no ARP entry, WinBox/WebFig ports both closed), while the unit stayed alive and visible at Layer 2 (WinBox Neighbors/MNDP still showed identity, MAC, version, climbing uptime). Two plain power-cycles (unplug at the router, same procedure as the device-mode unlock) did **not** recover it that time.
**What actually recovered it:** a **Reset Configuration** (WebFig/WinBox Quick Set → System → Reset Configuration), not a power cycle. That's a real cost — it wipes the hotspot, tickets, firewall, and VPN config (device-mode gates survive it, see below) and requires a full rebuild. See "Recovering from an IP-stack wedge" below for the decision process and the full rebuild sequence that was actually used.
**Updated conclusion:** treat the open-network/no-password change as the one confirmed-reproducible trigger, on any RouterOS version including 7.25.2 — just don't do it live on a production unit. If a client ever needs an open (no-password) hotspot Wi-Fi, set that at the **factory-default stage before building anything on top of it**, or test it on a spare unit first, never as a live edit to a working deployment.

- This matches a known, still-not-fully-resolved class of bug reported across many RouterOS 7.x versions on hAP ax²/ax³ hardware specifically — forum reports describe the wifiwave2 radio needing a "hardware reset" after certain config changes, sometimes daily, with mixed success recovering it ([MikroTik forum: wifi hardware reset issue on hap ax3](https://forum.mikrotik.com/t/wifi-hardware-reset-issue-on-hap-ax3/169546)). It isn't unique to this one router or this one config.
- **Before assuming a full factory reset is required, try a plain power cycle first** — unplug the power cable at the connector that plugs into the router itself (same spot as the device-mode procedure above), wait a few seconds, plug back in. At least one independently reported case found a software `/system reboot` did **not** clear a wedged radio, but a full power cycle did — and a power cycle preserves the entire configuration, unlike a reset. **Always try this before wiping and rebuilding from scratch** — it may turn an hours-long rebuild into a two-minute recovery.
- The router was also flagged with MikroTik's own **"Important security update"** banner on 7.20.8 (recommending 7.24.2 stable or 7.23.4 long-term — confirmed as a real fixed vulnerability, not just a nag: [MikroTik forum: Important security update](https://forum.mikrotik.com/t/important-security-update/272851)). Upgrading is worth doing for that reason alone, but **don't expect it to also fix this Wi-Fi-wedging symptom** — nothing found in the 7.23.4/7.24.2 changelogs specifically addresses it, and some users reported new regressions (e.g. PPPoE flapping) after 7.24.2. Do the upgrade itself with physical access on hand, same caution as any other risky change on this device.
- Practical approach until the real trigger is isolated: change one Wi-Fi setting at a time (not SSID + password + security profile all at once), ideally with physical/local access available in case it wedges, and check **System → Log** immediately afterward (if still reachable) for anything the radio driver logged right before it dropped — useful both for your own diagnosis and as evidence if this ever needs a MikroTik support ticket with a `supout.rif` file.

## Recovering from an IP-stack wedge (router alive at L2, dead at L3/L4)

Symptoms: ping/ARP/WinBox(8291)/WebFig(80) all fail, but WinBox's **Neighbors tab (MNDP)** still shows the unit — identity, MAC, RouterOS version, a climbing uptime. This means the network card and MNDP broadcast are alive but the control plane is hung. Diagnostic/recovery order, cheapest first:

1. **A real power-cycle, not a reboot** — unplug at the connector that plugs into the router itself, wait a full minute (not just a few seconds — a short unplug/replug twice in a row was not enough to recover one real incident; a full minute on the next attempt wasn't tried in time to know if it would have helped either, so don't assume a quick cycle is conclusive before escalating).
2. **Try WinBox by MAC address** (double-click the Neighbors row, not typing the IP) — bypasses IP entirely. If this *also* fails with something like `MacConnection syn timeout`, that's a stronger signal the control plane itself is hung, not just the IP stack specifically — go to step 3 sooner rather than retrying this.
3. **Reset Configuration** (Quick Set → System → Reset Configuration). This brought the unit back when power-cycling and MAC-connect both failed. Costs: wipes hotspot/tickets/firewall/VPN config (device-mode `hotspot=yes`/`scheduler=yes` gates survive this — confirmed, no need to redo the power-cycle unlock dance). Only escalate to Netinstall (full reflash, see `netinstall64-*` folder) if Reset Configuration itself doesn't bring IP connectivity back.

### `auto-before-reset.backup` is not a safety net — don't count on it

RouterOS automatically saves a `auto-before-reset.backup` file to Files right before a Reset Configuration runs (documented behavior, `/system backup load name=auto-before-reset.backup password=""` to restore). **This looked like a fast path back to the full previous config (hotspot, real ticket codes with their actual remaining time, VPN) — it wasn't.** Loading it here only restored a near-empty default config (one hotspot pool, no hotspot server, no VPN, 1 leftover user) — almost certainly a stale file from a much earlier reset, long before this deployment's hotspot/VPN existed, since the filename doesn't appear to be re-validated against *when* it was actually written. **Treat it as a maybe, verify immediately (`/ip hotspot print`, `/interface wireguard print`, `/ip hotspot user print count-only`), and have the manual rebuild path (below) ready to go without wasting time if it comes back empty.** It cost one extra reboot cycle here but no real damage — the subsequent manual rebuild cleaned up the leftover `default-dhcp`/`defconf` artifacts fine.

### Full manual rebuild sequence (what actually worked, 2026-12-05)

With the router back at a bare Reset Configuration state (or after a disappointing backup-load):

1. Confirm `/system/device-mode/print` still shows `hotspot: yes` — it survives Reset Configuration, no need to redo the unlock.
2. Clear the factory default-config's own DHCP artifacts first — they collide on the same interface/range as the hotspot's: `/ip dhcp-server network remove [find]`, `/ip dhcp-server remove [find]`, `/ip pool remove [find]`.
3. Upload `rebuild-hotspot.rsc` to Files (root, not the `hotspot` subfolder) and `/import file-name=rebuild-hotspot.rsc` — this one file is the complete build (pool, hotspot server/profile, DHCP, NAT masquerade, admin IP-binding, all 5 user profiles + on-login script, the expiry scheduler, and placeholder tickets). **Do not also run `rebuild-hotspot-part2.rsc` or `setup-tickets.rsc` after it** — both duplicate large chunks of it and will throw a wall of "already have such..." errors (harmless but noisy, and confusing to debug mid-incident).
4. Then `/import file-name=regenerate-tickets.rsc` followed by `/import file-name=regenerate-tickets2.rsc`, in that order — these rename the placeholder tickets to the actual codes already printed and handed to clients, so existing paper vouchers keep working after a rebuild. Verify with `/ip hotspot user print` — real codes (e.g. `CDTLVR`, not `100001`) confirm it worked.
5. **Rebuild the firewall from scratch too** — a Reset Configuration (or a stale backup load) can leave **zero static firewall rules**, only the dynamic hotspot-generated ones (`D` flag). That means no WAN-facing protection at all for WinBox/WebFig — a real exposure on a live, internet-facing unit, not just a hotspot-functionality gap. Recreate the standard protective set (see below) before doing anything else remote-access-related.
6. Rebuild WireGuard from scratch (keys don't survive a reset, and there's no `.rsc` for this one — it's not scripted anywhere in this repo). See "Remote VPN access" below for the full sequence and its own gotchas from this same incident.

### Standard firewall ruleset to recreate after any reset

```
/ip firewall filter
add chain=input action=accept connection-state=established,related,untracked comment="defconf: accept established,related,untracked"
add chain=input action=drop connection-state=invalid comment="defconf: drop invalid"
add chain=input protocol=icmp action=accept comment="defconf: accept ICMP"
add chain=input action=accept in-interface-list=LAN comment="defconf: accept all from LAN"
add chain=input action=accept protocol=udp dst-port=<wireguard-listen-port> comment="allow WireGuard"
add chain=input action=drop in-interface-list=!LAN comment="defconf: drop all not from LAN"
add chain=forward action=fasttrack-connection connection-state=established,related comment="defconf: fasttrack"
add chain=forward action=accept connection-state=established,related,untracked comment="defconf: accept established,related,untracked"
add chain=forward action=drop connection-state=invalid comment="defconf: drop invalid"
add chain=forward action=drop connection-nat-state=!dstnat connection-state=new in-interface-list=WAN comment="defconf: drop all from WAN not DSTNATed"
```
Add the WireGuard accept rule (5th line) **in this same batch, in this position** — before the final "drop all not from LAN" — rather than inserting it later with `place-before=[find comment=...]` into a list that might already have duplicates. `place-before` matches the *first* rule with that comment; if duplicates exist (see next point), the new rule can land in the wrong place relative to the one that actually matters, and the WireGuard port gets silently dropped with no error anywhere to point at why.

**Pagination trap:** `/ip firewall filter print` (and `/ip firewall nat print`) truncate at the terminal's visible height and show a `-- [Q quit|D dump|down]` prompt for the rest — easy to paste only the visible page and think a rule (e.g. the NAT masquerade, or half the static filter rules) is missing when it's just scrolled off. **Use a targeted `print where comment="..."` (or `comment~"..."` for partial match) to check for one specific rule** instead of scrolling — it also conveniently shows that rule's real index number, so you can directly compare two rules' relative order (lower index = evaluated first) without needing the full list at all.
**Duplicate-rule trap:** repeated command pastes over a slow/laggy WinBox terminal session produced silent duplicate `add` commands here (ended up with 35 filter rules instead of ~19) — not fatal by itself (duplicate accepts/drops of the same condition are redundant, not conflicting), but it makes `place-before` unreliable (above) and makes the rule list hard to reason about. If a rule count looks implausibly high, the cleanest fix is `/ip firewall filter remove [find dynamic=no]` (keeps the hotspot's own dynamic `D`-flagged rules, wipes every manually-added static one) and re-paste the static block once, cleanly.

## WAN interface DHCP → static conversion — do this on-site, in this order

Converting the WAN-facing interface (e.g. `ether1`) from a DHCP lease to a static IP removes the single biggest cause of the port-forward/VPN silently breaking (lease drift). But it is also the easiest way to lock yourself out, **especially remotely** — if the admin/testing machine's own path to the router (and to the internet) happens to NAT out through that same WAN interface, dropping its only address kills WebFig access and general internet at the same instant, and only a physical/local reconnect to the router can recover it.

**Safe order (verified working on-site 2026-12-03):**
1. **IP > Addresses**: add the new static address on the WAN interface (it can coexist with the DHCP-assigned one momentarily — no conflict).
2. **IP > Routes**: add/enable a static default route via the gateway.
3. **IP > DNS > Settings**: add the gateway as a static DNS server.
4. Confirm WebFig is still reachable and Tx/Rx counters are moving — only **then** disable the DHCP client on that interface.
5. Re-check **IP > Addresses**: the static address should now be the sole, non-"D" (dynamic) entry.
6. Before reusing an IP that a previous DHCP lease held, check the router/ISP box's connected-devices list to make sure nothing else currently holds it.

Never disable the DHCP client *before* steps 1–3 are confirmed saved — that ordering is what causes the double outage (WebFig + internet) described above. Do this kind of change only with a confirmed independent/local fallback (someone physically on-site, a direct cable) in case something still goes wrong.

## Remote VPN access (WireGuard) for off-site ticket management

- Create a WireGuard interface on the router, add it to the **LAN** interface list (so WebFig/WinBox access over the tunnel is covered by existing LAN-sourced accept rules — no extra rule needed for that).
- Add exactly one firewall accept rule for the tunnel's UDP listen port, sourced from the WAN interface, and make sure it's positioned **before** the final drop-all-not-LAN rule — see the firewall ruleset and the `place-before`/duplicate-rule traps in "Recovering from an IP-stack wedge" above.
- **Check for an existing ISP-box port-forward rule before picking a listen-port.** If the router's WAN-side IP changed (very likely after any reset — see next point), a previous deployment's forward rule will still exist but point at a stale IP. In that case, **set the new WireGuard `listen-port` to match the existing forward rule's port** rather than picking a fresh one — it turns the ISP-box-side fix into "update one IP field" instead of "add a new rule, maybe delete the stale one, hope nothing else referenced the old port."
- If the ISP box has a real (even if dynamic) public IP — check its own WAN status page against an externally-detected IP to rule out CGNAT — use the router's own Cloud DDNS (`IP:Cloud`, DDNS Enabled = yes) to get a stable hostname instead of tracking the IP manually. `/ip cloud print` also directly shows the current detected `public-address` even without DDNS enabled — a quick way to get the real internet-facing IP without guessing or needing the ISP box's own status page.
- **The router's own WAN-side IP is not stable across a reset even if it "usually" doesn't change** — confirmed again here: it moved from `.100` to `.113` after this incident's Reset Configuration, which silently broke an existing ISP-box port-forward rule that still pointed at `.100`. This is the exact failure mode the "WAN interface DHCP → static conversion" section further below exists to prevent — doing that conversion is the actual fix; until it's done, **always re-check the port-forward's target IP after any router-side reset**, don't assume it's still correct just because it was working before.
- Port-forward the tunnel's UDP port on the ISP box to the router's WAN-side address. Prefer a DHCP reservation for the router's WAN MAC on the ISP box if available, so this forward never silently breaks on a lease change.
- On the remote peer (phone, etc.): use a **split tunnel** (allowed-IPs scoped to the tunnel subnet + the hotspot LAN subnet, not `0.0.0.0/0`) so the peer's own internet doesn't route through the client's line. Prefer generating the private key on the peer device itself ("create from scratch") and only exchanging public keys. When that's impractical mid-incident (e.g. guiding someone through re-pairing quickly with no time for back-and-forth app screenshots), generating the full keypair on the admin machine and handing over the private key once is an acceptable shortcut — standard X25519, can be done with pure Python and no extra library (verify any from-scratch implementation against a Diffie-Hellman reciprocity self-test: two random keypairs should derive the same shared secret both ways) — but still never log or reuse that private key afterward, and prefer the on-device method when there's time for it.
- Verify the tunnel is actually passing traffic via the **router's own** Peers list (Last Handshake age + nonzero Rx/Tx — `/interface wireguard peers print` shows `ENDPOINT-PORT=0` and no handshake if literally nothing has arrived yet, which is a clean signal the problem is upstream of the router, not on it), not the client app's status indicator, which can show a false "Connected" from a LAN hairpin path even when the real tunnel isn't the one in use.
- ISP box UI quirk worth checking for on any new deployment: on an Orange Burkina Livebox (F6600P/ZTE firmware), port-forwarding is **not** under a menu called "NAT/PAT" — it's under **Internet → Sécurité → "Transfert de port"**. Other ISP boxes will hide it somewhere equally non-obvious; don't assume the menu label.
- Converting the router's own WAN interface to a static IP (see above) is the fix that's actually been verified to hold. A DHCP reservation on the ISP box for the router's WAN MAC would avoid touching the router at all, but on the Livebox tested so far its basic UI didn't expose that option — check for it, but don't block on finding it.

## Ticket tier / validity tracking architecture

Each duration tier (2h / 12h / 24h / 7 days / 30 days, or whatever tiers a client needs) is a separate **hotspot user profile** — adding a tier means a new profile, not a per-ticket setting.
- Each ticket (`/ip hotspot user`) carries its remaining validity as plain text in its **Comment** field: `PEND:<minutes>` before first use, `MIN:<minutes>` counting down after first use.
- An **on-login script** attached to the profile converts `PEND:<minutes>` → `MIN:<minutes>` the instant a ticket is first used — this is what makes validity count from first connection, not from the moment the ticket was created, and not from cumulative connected time across sessions.
- A **scheduler job** (e.g. every 15 minutes) decrements every active `MIN:` comment by the interval, and disables+kicks the user once it reaches 0.
- Username and password are both set to the same ticket code — there's no separate client identity, just a voucher that's valid until it expires or runs out.

## Bulk ticket / hotspot-user edits

The WebFig Terminal applet is canvas-rendered and does **not** reliably accept synthetic/automated keystrokes (commands silently never appear even though requests fire) — don't use it for scripted changes.

Instead: **System > Scripts** → New → paste the RouterOS commands into the plain `Source` textarea (an ordinary HTML textarea, unlike the Terminal — automation can fill it reliably) → tick `read`+`write` under Policy → Apply/OK to save → use the **Actions** dropdown (a real `<select>`; use `form_input`, not a click, since clicking the Actions button directly can get it stuck toggling) → **Run Script**. `Run Count` incrementing plus a `Done` status/timestamp confirms execution; always verify the actual target list afterward. Delete the script afterward if it contains sensitive data (e.g. plaintext ticket codes) — otherwise harmless to leave.

This is the way to do any bulk regeneration (new ticket batch, renaming/resetting many users at once) instead of one-by-one GUI edits.

## Ticket code format

Avoid sequential/numeric codes (`100001`, `100002`, ...) — trivially guessable by incrementing, and that's exactly the kind of thing a free rider will try. Use random letters at the same length instead:
- Alphabet: uppercase letters minus `I`/`O` (visually confusable with `1`/`0`): `ABCDEFGHJKLMNPQRSTUVWXYZ`.
- Keep **one fixed leading letter per tier** (e.g. `C`=2h, `D`=12h, `J`=24h, `S`=7 days, `M`=30 days) followed by random trailing letters, rather than making the whole code pure-random. Pure-random with no tier signal looks more secure on paper, but breaks real usage: both the client ("what did I pay for?") and the seller ("what am I selling?") need to read the duration straight off the code itself, not rely on a separate "Validité : X" label that could get mis-printed, smudged, or torn.
- 6 characters total (1 tier letter + 5 random) gives 24^5 ≈ 7.96M combinations per tier — overwhelmingly better than a sequential counter, while still short enough to type on a phone keyboard.
- `generate_tickets.py` (in the repo this skill ships alongside) generates a new batch end to end — codes, the `.rsc` to paste into **System > Scripts**, and the voucher PDF — standard-library Python only, no AI/network dependency. Copy `tickets_config.example.json` to `tickets_config.json`, edit tier counts/prices/branding, run the script. This exists specifically so ticket generation never depends on having Claude available.

## Ticket voucher PDFs

Generate as a single self-contained HTML file (inline CSS, no external requests), then print via a headless browser (`msedge.exe --headless --disable-gpu --no-pdf-header-footer --print-to-pdf`), which respects the document's own `@page`/CSS directly — no separate PDF library needed. `generate_tickets.py` does this automatically.

**Gotcha: if Edge is already running under the normal user profile, headless `--print-to-pdf` can hand off to that running instance and return control (exit code 0) before the PDF is actually written** — checking for the output file immediately after the command returns can find nothing there yet. Pass `--user-data-dir=<a throwaway folder>` to avoid sharing the locked profile, and poll for the output file for several seconds rather than checking once immediately.
Use one continuous CSS Grid across all vouchers (e.g. `grid-template-columns: repeat(3, 1fr)`) rather than a page-per-tier layout — a per-tier page with few items per page wastes a lot of paper on blank space. Give each voucher card `break-inside: avoid` so pagination never splits one, and use a tier-colored left border (not a hard page break) to keep tiers visually distinguishable. Render to PNG (e.g. via PyMuPDF) to visually confirm no card is cut across a page boundary before handing it off.

## Login page content constraints

An unauthenticated hotspot client can only reach whitelisted walled-garden addresses — any external CSS/font/image/JS reference on the login page is unreliable until *after* login. Keep the login page fully self-contained: inline `<style>`, inline SVG icons, no external requests. Preserve MikroTik's template logic (`$(if chap-id)...$(endif)`, `$(link-login-only)`, hidden `dst`/`popup` fields, `$(if error)`, `$(username)` value retention) even when redesigning the visual layer — it's what makes both CHAP and PAP login-by modes keep working.

### Single field for username+password

Since username and password are always the same ticket code, a two-field form forces a visitor to type the same code twice — real, reported friction, especially on top of the Wi-Fi's own WPA2 password. Collapse to one visible field:
- Keep only the password-type input visible; add `<input type="hidden" name="username" value="$(username)">` inside the form.
- Replace any CHAP `doLogin()` handler with a single `submitTicket()`: read the one visible field's value, mirror it into the hidden `username`, then — only inside `$(if chap-id)...$(endif)` — fill and submit the hidden CHAP `sendin` form (hashed password) and `return false`; otherwise fall through to `return true` and let the visible form post normally (PAP, both fields = the code). This keeps both login-by modes working with one field instead of two.
- `autocapitalize="characters"` on the field saves a manual shift-tap per letter on mobile when codes are uppercase-only.

### Per-client branding

Each deployment is for a different client business. Treat the header/title, the contact block (installer's name, phone, and optionally a link to your own business site for upsell), and the Wi-Fi SSID referenced in the instructions as per-client variables to fill in on a shared template — not a one-off rewrite each time. Keep the page fully self-contained regardless (see walled-garden constraint above).
