# Changelog

All notable changes to **windows-pc-doctor** are documented in this file.

## [1.0.0] - 2026-12-12

### Added
- Initial public release of the `windows-pc-doctor` Agent Skill and native PowerShell engine (`skills/windows-pc-doctor/scripts/pc_doctor.ps1`).
- **Diagnostics (`diagnose`):**
  - 2-sample live CPU%, true disk Active% (`0-100%`), and read/write latency (`ms`) via `Win32_PerfRawData_*`.
  - Real RAM pressure metrics (`Commit %`, `Pages/s`, `PoolNonpaged`, `Memory Compression`) and Top 12 Private RAM grouped by app.
  - Language-independent `PROCTHROTTLEMAX` hex-to-percentage decoding (AC/DC), battery health/wear, native Intel/AMD/NVIDIA GPU telemetry + `nvidia-smi`, PnP driver error check, pending Windows Update reboot, and Fast Startup uptime warning.
  - Zero-noise XPath Event Log query (last 7 days) covering CPU throttling (`37`), power/thermal (`41/86/87`), disk/NVMe/NTFS/Volsnap (`7/11/51/55/129/25`), BSOD (`1001`), `WHEA` (`17/18/19`), GPU resets (`4101/13/14/153`), and app crashes/hangs (`1000/1002`).
  - Automatic Administrator enrichment: detailed SMART (`Wear %`, NVMe temperature, read/write errors) and VSS Shadow Copy sizing.
- **Disk Mapper (`diskmap`):**
  - Time-bounded Win32 BFS scanner with automatic pure `.NET` fallback for restricted/CLM environments.
  - Hidden space-hog probes (Docker/WSL `*.vhdx`, Windows Update cache, CBS logs, Installer, CrashDumps, Recycle Bin, VSS) and Top 15 largest individual files (`>= 300 MB`).
  - Automatic level-2 drilldown on secondary drives (`-Drive D`, etc.).
- **Startup Management (`startup-audit`, `startup-disable`, `startup-enable`):**
  - Full 7-scope coverage (`HKCU_Run`, `StartupFolder_User`, `HKLM_Run`, `HKLM_Run32`, `StartupFolder_All`, `MSIX`, `ScheduledTask`).
  - 100% reversible toggling via `StartupApproved` / `MSIX State`, universal `-Preset Heavy`, comma-separated `-Names`, built-in AV/driver/OneDrive protections, and blanket wildcard blocking.
- **Safe Cleanup (`cleanup-safe`):**
  - Age-filtered (`-MinAgeHours 24`) temp cleanup, `%LOCALAPPDATA%\CrashDumps`, optional Recycle Bin, and explicit `[ACCESS DENIED]` reporting when non-Admin.
- GitHub Actions Windows CI workflow (AST check, `SKILL.md` frontmatter validation, and read-only smoke tests).
