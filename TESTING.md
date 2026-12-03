# Validation for v0.1.0 preview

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
