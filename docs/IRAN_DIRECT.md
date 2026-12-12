# Iran Direct — Iranian sites direct, everything else via VPN

> خلاصه: در صفحهٔ **Routing** گزینهٔ **Iran Direct** را انتخاب کنید.
> سایت‌ها و IPهای ایرانی مستقیم با اینترنت خودتان باز می‌شوند،
> بقیهٔ ترافیک (از جمله بازی‌ها و تلگرام با TUN) از VPN رد می‌شود.
> برای برگشت، Global یا Rules را انتخاب کنید و Reconnect بزنید.

**Iran Direct** is a routing-mode preset (`routingMode: "iran-direct"`)
implementing, natively for Connective's sing-box core, the setup
documented for v2rayN (`v2rayN-Iran-Split-Tunnel-FA.md`): Iranian
destinations bypass the proxy on your own connection/IP, everything
else goes through your server. Pick it with one tap/click:

- **Desktop:** Routing page → *Routing mode* → **Iran Direct**
  (alt-route sidebar icon, first panel).
- **Android:** Settings → *Routing* → **Iran Direct**.

Picking it also selects **proxy-aware DNS** (the DNS half of the
preset, below). Apply-on-next-connect rules apply as usual — if you
are already connected, use the *Reconnect to apply* banner.

> This mode needs **TUN** to capture all apps (the default). With TUN
> off it still routes proxy (`mixed` inbound) traffic by the same
> rules, but apps that don't use the local proxy won't be captured.

## How it maps from the v2rayN guide

| v2rayN guide step | Connective equivalent |
|---|---|
| TUN on, System Proxy = Clear | TUN on (Routing page). There is no system-proxy step to undo: Connective's mixed inbound is loopback-only, TUN captures the rest. |
| Domestic DNS `178.22.122.100` (Shecan), Bootstrap = router IP, Remote = Cloudflare DoH | Iran DNS profile (below). Bootstrap is the OS resolver (`local-dns`) instead of a hardcoded router IP — the OS resolver already points at the router, and any LAN may use a different gateway than `192.168.1.1`. |
| Replace `geosite.dat`/`geoip.dat` with Chocolate4U Iran builds (else `failed to check code IR ... EOF`) | Not needed. sing-box has no `.dat` files; the Iran sets are the upstream SagerNet **binary rule-sets** (`geoip-ir.srs`, `geosite-category-ir.srs`), referenced by URL at runtime and seeded on disk automatically (next section). There is no *Update Geo Files* button that can undo it. |
| Copy two `.srs` into `bin\srss` via `curl --proxy socks5h://127.0.0.1:10808` (PowerShell) | Automatic. No Administrator/PowerShell steps anywhere in this feature. |
| Routing set `Iran-Direct`: `geoip:ir → direct`, `geosite:ir → direct`, final `proxy` | Same two rules against the `.srs` sets, same final. LAN/private also stays direct (Rules-mode posture). |
| Domain strategy `AsIs` | Domain matching happens after sing-box `sniff`, so TUN traffic is matched by its real hostname without forcing `AsIs`. |
| tray → Routing → tick `Iran-Direct`, Restart core | Routing mode radio (above) + reconnect. |

## Generated configuration

Route rules (after sniff/DNS-hijack and after any per-app split
rules, which still win):

1. `rule_set: geoip-ir` → `direct` — Iranian IPs, including
   connections whose name never reaches a rule (hardcoded IPs,
   app-resolved DNS).
2. `rule_set: geosite-ir` → `direct` — Iranian domains
   (`.ir` plus Iranian services on foreign suffixes, e.g.
   `digikala.com`), matched after sniffing.
3. `ip_is_private` → `direct` (LAN stays local).
4. `final: proxy` — everything else through your server.

DNS profile (`dnsMode: proxy-aware` + Iran Direct):

| Server | Use |
|---|---|
| `iran-dns` — UDP `178.22.122.100` (Shecan) | `geosite-ir` names only; direct (it is an Iranian resolver answering with Iranian CDN IPs) |
| `iran-dns-2` — UDP `185.51.200.2` (Shecan secondary) | fallback for `geosite-ir` names when the primary times out or returns SERVFAIL/REFUSED |
| `remote-dns` — `https://cloudflare-dns.com/dns-query`, detour `proxy` | everything else (primary) |
| `remote-dns-2` — `https://dns.google/dns-query`, detour `proxy` | fallback for everything else (final) |
| `local-dns` — OS resolver | bootstrap: resolves the DoH hostname and server names pre-tunnel; `clash_mode: direct` |

Failover is real, not just extra server entries: each primary is
queried with sing-box `evaluate` (3s timeout) and a usable answer is
returned via `respond`; a timeout or SERVFAIL/REFUSED falls through
to the backup for the same query class. There is deliberately no
fallback to `local-dns`, which would leak lookups to the LAN/carrier
resolver.

Choosing **System** DNS afterwards overrides this profile (route
rules stay). The guide's DNS warning applies in spirit: if Iranian
names resolved through a foreign resolver, they'd point at foreign
CDN edges and the direct rule would do the wrong thing — the
geosite DNS rule above is what prevents that.

## Rule-set files: seeds, proxy fetch, and the fatal case

A sing-box **remote** rule-set with neither cache nor initial file
is fatal at startup when its download fails (verified on sing-box
1.14.1: `initialize rule-set ... Get "https://...": connection
refused`). A connect must never brick because GitHub hiccuped, so
Iran Direct layers it:

1. **Seed (best-effort, direct).** Before starting the core, the
   daemon (desktop) / engine (Android) downloads both `.srs` files
   once into `<dataDir>/rule-sets/` (`~/.local/share/connective/rule-sets/`
   on desktop Linux) if missing or implausibly small. The config
   references them as `initial_path`.
2. **Via-proxy fetch (fallback + refresh).** The rule-sets also
   carry their `https://raw.githubusercontent.com/SagerNet/...`
   URLs with an `http_client` detour to the proxy outbound
   (the sing-box 1.14 replacement for the deprecated
   `download_detour`), refreshed every 24h and on every start.
   This is the path that works when github-raw is filtered direct
   but your server can reach it — the same trick the guide uses
   with `--proxy socks5h://127.0.0.1:10808`.
3. **Seed present + fetch fails** → non-fatal `ERROR` log; the seed
   carries the session and the next start retries the fetch.
4. **No seed + fetch fails** → the core exits at startup and the
   connect fails with that error in the Logs view. Fix the server
   or the connection, then reconnect — or delete
   `<dataDir>/rule-sets/` and reconnect to re-seed.

Only two small files are involved today (~13 KB geoip, ~2 KB
geosite); if a direct download ever returns an error page instead,
the size sanity check in `rulesets.Ensure` refuses to seed it.

## Conflicts

- **Kill switch:** mutually exclusive, rejected by
  `settings.update` with a named error (same policy as split
  tunneling). The kill switch's firewall allows only the server
  endpoint/LAN/TUN egress, so the core's direct sockets to Iranian
  IPs would be dropped. Turn Iran Direct or the kill switch off.
  On desktop the Routing page explains instead of silently
  ignoring the tap.
- **Split tunneling**: "bypass" composes (a bypassed app goes
  direct regardless of destination; Iran Direct decides for
  everything else). Split **"only" + Iran Direct is rejected** by
  `settings.update` (named error, both engines): the per-app rule
  would route listed apps via the proxy even to Iranian sites,
  silently voiding Iran Direct for them — pick bypass/off or
  another routing mode instead.
- **System DNS** overrides the bundled DNS profile (above).

## Verify it works

With Iran Direct active and connected (Linux/macOS):

```bash
curl -4 -s https://api.ipify.org   # your server's foreign IP
curl -4 -s -o /dev/null -w "%{http_code} ip=%{remote_ip} t=%{time_total}s" https://www.digikala.com
# expect 200 quickly; the Logs view shows the connection outbound as direct
curl -4 -s -o /dev/null -w "%{http_code} ip=%{remote_ip} t=%{time_total}s" https://ip.sb
# expect 200 via the VPN
```

Windows (PowerShell equivalent):

```powershell
curl.exe -4 -s https://api.ipify.org
curl.exe -4 -s -o NUL -w "%{http_code} ip=%{remote_ip} t=%{time_total}s" https://www.digikala.com
```

Other Iranian checks: `divar.ir`, `cafebazaar.ir`, `zoomit.ir`,
`aparat.com`. (As in the guide: `www.varzesh3.com` does not exist,
and a few `myip.*` services are dead upstream — ignore those.) If a
browser disagrees with curl, turn off the browser's own *secure
DNS* — it resolving names itself bypasses the DNS profile above;
the geoip rule still catches Iranian IPs as a safety net.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Iranian site loads with a foreign IP / Digikala dies mid-TLS | Mode not applied to the running tunnel | Reconnect (banner) after selecting Iran Direct; check the connection's outbound in Logs (`direct` expected) |
| Connect fails immediately, log shows `initialize rule-set ... Get "https://raw.githubusercontent.com/..."` | No seed and the via-proxy fetch also failed (server down steps 1–2 above) | Fix/replace the server, reconnect; or switch back to Global/Rules |
| Log shows `fetch rule-set ... ERROR` but tunnel works | Refresh failed; seed is carrying you | Nothing urgent — next connect retries; check server reachability to github-raw |
| Nothing resolves at all after enabling | DNS profile overridden or broken upstream | DNS → Proxy-aware (re-select Iran Direct), reconnect; test `nslookup www.digikala.com` |
| LAN device unreachable while active | Should not happen (`ip_is_private` is direct) | Check the app isn't in an "only these apps" split list excluding it |

## Revert

Routing → **Global** (or **Rules**) → Reconnect. The seed files in
`<dataDir>/rule-sets/` are harmless leftovers; delete the directory
to remove them. No core files were modified, so there is nothing
else to restore.
