# Validation

## RosenMeow changes

- The wizard has one subscription/node input. Tests cover migrating legacy
  secondary subscriptions from config and UCI, deduplicating, adding a third
  subscription, applying isolated groups, and saving/reloading a single list.

- JavaScript suites pass with isolated subscription groups, all-provider AI,
  subscription metadata naming, and EU/unknown flags in wizard input.
- Generated presets route all four Avito domain suffixes to DIRECT and read
  legacy QuattroWrt/RosenWRT and new RosenMeow configuration markers.
- Deployed the content-stamped wizard, overview and generator on the Cudy test
  router, with a private backup. The running controller reports DIRECT for
  all four Avito rules; unrelated configuration and selector choices are retained.
- Router-originated HTTPS connectivity returned 204; Avito returned 429.
  Successful browser access to Avito is not yet confirmed.
- These changes are not a new packaged release. The v0.1.1 installer still
  downloads its original, checksum-pinned legacy-named archive.
- RosenMeow branding is checked in the canonical menu and UI modules. Updated
  the Russian catalogue and deployed it with the stamped assets; the menu and
  HTTP-served overview, wizard and maintenance modules were verified on Cudy.
  The routing configuration hash was unchanged during this UI-only deployment.

## v0.1.1 routing preset

- JavaScript regression tests cover exact rule order, group/provider membership,
  inline/provider exclusions, separate subscription reload and fresh wizard defaults.
- The routing policy was compared read-only against the source router: no router
  configuration, selected nodes or networking was changed.
- The first rule additionally routes the local subscription-fetch listener to
  Proxy; it does not change ordinary LAN routing.
- Pinned ARM64 meow accepted generated inline-only and two-subscription configs
  with `-t` in the isolated VM. This is offline validation: uncached rule-provider
  payloads remain empty during the test, not proof of successful list downloads.
  The core was not started for traffic interception; the VM was shut down after.
- No browser-driven activation with real subscriptions is claimed.

## v0.1.0 installation baseline

- GitHub Actions on Linux: static checks, JavaScript and shell regression suites,
  plus the inherited disposable-container installer tests.
- Clean OpenWrt ARM64 VM (512 MB RAM): preflight, archive SHA-256 checks, meow
  self-test, configuration backup, LuCI installation and pinned Zashboard install.
- Post-install: no running core, no meow nftables table, interception disabled,
  core autostart disabled, dashboard present, repeat installation refused,
  direct HTTPS returned 204.
- The VM initially could not fetch the core release from GitHub. For the install
  rehearsal the exact upstream archive was downloaded on the host and staged in
  the VM, retaining the installer's hash verification. The unpublished source
  release was staged the same way. Zashboard was downloaded normally by the VM.
- No production subscription or node credentials are needed by these tests.

This is not certification for every router. ARMv7 and x86-64 targets have not had
equivalent full installation rehearsals. Full router reboot and browser-driven
wizard activation are not covered by this clean-install rehearsal.

Known issue: the inherited concurrent stale-lock stress test passed in one CI
run but failed in another (10 of 12 counter updates). Its cause is not resolved.
Avoid concurrent firewall/power operations; this preview is not a production
stability guarantee.
