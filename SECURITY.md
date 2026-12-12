# Security Policy

## Security & Privacy Model

`windows-pc-doctor` is engineered to be safe for personal and enterprise Windows machines:

1. **100% Local & Offline:** The script makes zero outbound network calls, downloads nothing, and sends zero telemetry.
2. **Read-Only by Default:** `diagnose`, `diskmap`, and `startup-audit` never modify files, services, or Windows Registry keys.
3. **Reversible Startup Changes:** `startup-disable` never deletes Registry `Run` entries or Startup shortcuts. It only writes standard Windows `StartupApproved` binary flags and MSIX `State` DWORDs (identical to Windows Task Manager). Every change is reversible via `-Mode startup-enable`.
4. **Protected Categories & Guardrails:**
   - Antivirus tools, core hardware drivers (audio, GPU, touchpad), and `OneDrive` are protected against disabling across both `-Preset Heavy` and `-Names`.
   - Blanket wildcards (`*`, `?`) in `-Names` are rejected.
   - `cleanup-safe` preserves temporary files modified within the last 24 hours by default (`-MinAgeHours 24`) so active installers and apps are not disrupted.
5. **Why `Add-Type` / Win32 P/Invoke in `diskmap`?**
   - `diskmap` compiles a small C# helper calling `kernel32.dll` (`FindFirstFileExW`) exclusively to inspect file attributes (`FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS`) without triggering OneDrive cloud downloads and to scan large directories quickly.
   - If blocked by Constrained Language Mode (CLM) or corporate EDR, `diskmap` automatically falls back to pure `.NET` directory enumeration.

## Reporting a Vulnerability

If you discover a security issue, unsafe edge case, or potential data-loss bug:
- Please **do not** open a public issue with exploit details.
- Report it privately via GitHub Security Advisories on this repository, or open a minimal issue requesting a private contact channel.
