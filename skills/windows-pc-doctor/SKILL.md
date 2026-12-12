---
name: windows-pc-doctor
description: >-
  Safely diagnoses and optimizes Windows 10/11 PCs experiencing freezes,
  slowdowns, overheating, loud fans, RAM pressure, crashes/BSODs, or full
  drives. Use whenever a user reports a slow or freezing Windows PC, asks to
  map what is filling up a drive, wants to audit or disable heavy startup apps,
  or requests preventive Windows maintenance.
---

# Windows PC Doctor — Safe Diagnostics & Optimization

Runs comprehensive triage for hardware, CPU, real RAM pressure, thermals/throttling, GPU, disk health/latency, driver errors, critical Windows Event Logs (BSODs, disk failures, app crashes), and startup entries using a single native PowerShell script ([scripts/pc_doctor.ps1](./scripts/pc_doctor.ps1)) — **100% local**, zero network access, and zero external dependencies.

## How to Run

Resolve `scripts/pc_doctor.ps1` **relative to the directory where this `SKILL.md` is installed**, and execute it via Windows PowerShell 5.1+ or PowerShell 7+:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<SKILL_DIR>\scripts\pc_doctor.ps1" -Mode <MODE>
```

> Works without Administrator privileges. When run **elevated (Administrator)**, the script automatically unlocks detailed SSD/HDD SMART health (NVMe temperature, wear %, read/write errors), VSS Shadow Copy usage, `C:\Windows\Temp` cleanup, and `HKLM` startup management.

| Mode (`-Mode`) | Purpose | Typical Time |
| :--- | :--- | :--- |
| `diagnose` | Collects privilege level, pending reboot, uptime, hardware/RAM slots, battery health/wear, active power plan (`PROCTHROTTLEMAX` decoded to `%`), 2-sample live metrics (per-process CPU, real disk Active `%`, read/write latency in `ms`), RAM pressure (`Commit %`, `Pages/s`, `PoolNonpaged`, `Memory Compression`), ACPI thermals, native GPU (Intel/AMD/NVIDIA) + `nvidia-smi`, PnP driver errors, 7-day XPath critical Event Logs (throttling, power, disk/NVMe, NTFS, Volsnap, BSOD, WHEA, GPU resets, app crashes/hangs), and active startup items. | ~5–15s |
| `diskmap` | Time-bounded BFS disk space mapper (`-MaxTotalSec 22`, `-BudgetMs 800`, with automatic pure `.NET` fallback if `Add-Type` is blocked), instant probes for hidden hogs (Docker/WSL `*.vhdx`, Windows Update, CBS, Installer, CrashDumps, Recycle Bin, VSS), and **Top 15 largest individual files** (`-MinFileMB 300`). Supports `-Drive D` for other volumes. | ~8–25s |
| `startup-audit` | Lists all startup entries across `HKCU_Run`, `StartupFolder_User`, `HKLM_Run`, `HKLM_Run32` (WOW6432Node), `StartupFolder_All`, `MSIX/Store`, and non-Microsoft `AtLogon` `ScheduledTask` with their true `ENABLED`/`DISABLED` state. | ~1–2s |
| `startup-disable` | **100% reversible** disable using native Windows `StartupApproved` and `MSIX State=1` flags (synced with Task Manager). Automatically protects antivirus, core drivers, and `OneDrive` (pass `-IncludeOneDrive` to opt in). Supports `-Preset Heavy`, `-Names "App1,App2"`, and `-DryRun`. Rejects blanket wildcards (`*`). | ~1s |
| `startup-enable` | Re-enables any previously disabled entry via `-Names "Name1,Name2"`. | ~1s |
| `cleanup-safe` | Previews (`-DryRun`) or deletes only aged temporary files (`> 24h`, configurable via `-MinAgeHours`) in `%TEMP%`, `%SystemRoot%\Temp` (when Admin), `%LOCALAPPDATA%\CrashDumps`, and optionally the Recycle Bin (`-IncludeRecycleBin`). Reports `[ACCESS DENIED]` explicitly when elevation is missing. | ~2–5s |

## Standard Workflow

1. **Immediate Triage (`-Mode diagnose`):**
   - Always run this first for any complaint of freezing, lag, overheating, loud fans, or crashes.
   - Classify bottlenecks using these thresholds:
     - **Critical Disk:** `< 10%` free (or `< 15 GB` on SSD), `Active >= 90%`, latency `>= 30 ms` on SSD (`>= 80 ms` on HDD), or events `disk`, `stornvme/storahci 129`, `Ntfs 55/137`, or `Volsnap 25`.
     - **Critical RAM / Memory Pressure:** physical RAM `>= 85%`, **Commit `>= 85%`**, `Pages/s >= 500` (thrashing), `Memory Compression > 400 MB`, or `PoolNonpaged > 600 MB`.
     - **Throttling / Thermal / Power:** `LimitFlags > 0`, `PROCTHROTTLEMAX < 100%`, or `Kernel-Processor-Power ID 37` / `Kernel-Power ID 41/86/87`. If ACPI thermal zones are unavailable or stuck at a static dummy value, **explicitly tell the user** that core temperatures could not be read natively (recommend HWiNFO/CoreTemp).
     - **Stability / Drivers / OS:** `BugCheck 1001`, `WHEA-Logger 17/18/19`, `Display/nvlddmkm/amdwddmg 4101`, recurring app crashes/hangs (`1000/1002`), PnP devices with driver errors, `Uptime >= 7 days` (Fast Startup state buildup), or a pending Windows Update reboot.
     - **Background Load:** `MsMpEng`, `OneDrive.Sync.Service`, multiple browsers, or Electron launchers dominating CPU, private RAM, or disk I/O.

2. **On-Demand Actions (ALWAYS preview with `-DryRun` and get confirmation first):**
   - **Map a full drive:** run `-Mode diskmap` (pass `-Drive D` or `-MinMB 500` as needed).
   - **Trim startup load:** run `-Mode startup-disable -Preset Heavy -DryRun` (or `-Names "App1,App2"`) first, show the exact affected items to the user, and **only remove `-DryRun` after explicit approval** (the preset includes work/collab apps like `Teams`, `Slack`, `Zoom`, and `Docker Desktop`).
   - **Safe temp cleanup:** run `-Mode cleanup-safe -DryRun` (add `-IncludeRecycleBin` if requested) and execute only after explicit confirmation.

## Mandatory Safety, Privacy & Reversibility Rules

- **100% local & read-only by default:** `diagnose`, `diskmap`, and `startup-audit` never modify files or registry keys.
- **Explicit consent before mutations:** never run `startup-disable` or `cleanup-safe` without a prior `-DryRun` and user approval (unless the user explicitly requested that exact change).
- **Never delete personal files, projects, AI models, WSL/Docker `.vhdx` disks, or user folders** without listing paths/sizes and obtaining explicit confirmation.
- **Built-in protections:** antivirus, core drivers (audio, GPU, touchpad), and `OneDrive` are protected by default. Never pass `-Force` unless explicitly instructed by the user.
- **Reversibility:** startup changes only toggle Windows `StartupApproved` / `MSIX State` flags and can be reverted anytime via `-Mode startup-enable -Names "Name1,Name2"` or Windows Task Manager.
- **Post-action verification:** after `startup-disable`, confirm `OK DISABLE` in output; after `cleanup-safe`, report updated free disk space.

## Response Format

Keep the report clear, structured, and in the user's language:
1. **Health Summary Table** (Disk/Latency, RAM/Commit, CPU/Power/Clock, Thermals/GPU, Stability/Events + status).
2. **Root Causes** directly linked to the reported symptoms (distinguishing measured facts from what requires Admin or an external sensor tool).
3. **Safe Action Plan** with estimated GB/RAM/CPU impact — waiting for confirmation before applying changes.
