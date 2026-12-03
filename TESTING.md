# Validation

## User-confirmed hardware installation — 2026-12-03

- Cudy TR3000 256MB v1, OpenWrt 25.12.6:
  `rosenmeow-aarch64_cortex-a53.apk` installed through LuCI Upload Package.
  The supplied installation log reports successful dependency installation,
  configuration self-test and post-install completion.
- The user subsequently confirmed that setup worked. This is a user report,
  not an automated browser test or an exhaustive routing/reboot validation.
- The isolated tests below retain their own, narrower scope.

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
- The legacy v0.1.1 archive is unchanged. The new installer uses the
  offline-latest release channel, published only by the offline release workflow.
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

The inherited stale-lock stress test intermittently lost counter updates.
The local fix replaces the removable shared lock directory with a permanent
registry and per-participant bakery tickets. The updated lock suite passed
13 tests under Git Bash, including 12 concurrent updates, dead participants,
bounded waits, and paused ticket publication. This does not yet establish
Linux CI or OpenWrt runtime validation of the new protocol.
The fix is not included in the published v0.1.1 archive: avoid concurrent
firewall/power operations on that version. This preview is not a production
stability guarantee.

## Offline bundle validation

- The builder packages committed source, SHA-256-pinned meow and Zashboard,
  all public rule-provider files exposed by the wizard, provenance and sums.
- ARM64, ARMv7/VFP and x86-64 get separate application archives. These are not
  firmware images and do not contain arbitrary OpenWrt kernel packages.
- Release workflow runs source checks and regression tests before building,
  then tests the x86-64 bundle in a disposable BusyBox container with networking
  disabled. The container simulates OpenWrt commands; it is not dataplane,
  kernel-module, reboot or real ARM-router validation.
- The offline sandbox test checks architecture/tampering/dependency rejection,
  installation of the real pinned x86 core, local dashboard/rules, fresh-install
  protection and absence of downloader/package-manager calls.
- Prerequisites are checked before changes; missing system dependencies are
  refused, never downloaded in offline mode. Runtime subscription fetches and
  subsequent rule updates still require the network.
# Native packages

Native APK/IPK payload checks cover file ownership, disabled defaults, complete
components, hook syntax and APK signature verification/rejection of unknown keys.
The x86-64 native payload and install/remove hooks are additionally rehearsed in
a network-disabled BusyBox container with simulated OpenWrt services. This is
not a LuCI Upload Package, ARM runtime or hardware/dataplane test.
The host OpenWrt apk also installs/removes the x86-64 APK in a throwaway database,
with scripts disabled and test-only dependency providers (not real kernel modules).
Packages are fresh-install only. APK requires importing the release public key.
