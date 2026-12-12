# Contributing to `windows-pc-doctor`

Contributions, bug reports, and improvements are welcome!

## Guidelines
1. **Stay Native & Language-Independent:**
   - Must work on **Windows PowerShell 5.1+** and **PowerShell 7+** with zero external modules or binaries.
   - Never rely on localized performance counter names (`Get-Counter` English strings break on non-English Windows). Use CIM/WMI (`Win32_PerfRawData_*` / `Win32_PerfFormattedData_*`) and Event Log XPath.
   - Keep `pc_doctor.ps1` string literals ASCII-safe so Windows PowerShell 5.1 never suffers UTF-8 BOM mojibake.
2. **Safety First:**
   - Never add destructive defaults. Any mutating mode must support `-DryRun` and protect antivirus, hardware drivers, and user data.
   - Never commit personal paths, usernames, or machine-specific app names.

## Local Verification Checklist
Before opening a PR, run these read-only checks on Windows:

```powershell
# 1. PowerShell AST syntax check (must report 0 errors)
$tokens = $null; $errs = $null
[void][System.Management.Automation.Language.Parser]::ParseFile(".\skills\windows-pc-doctor\scripts\pc_doctor.ps1", [ref]$tokens, [ref]$errs)
if ($errs.Count -gt 0) { $errs; exit 1 }

# 2. Smoke tests (100% read-only)
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode diagnose
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode startup-audit
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode startup-disable -Names "*,OneDrive,SecurityHealth" -DryRun
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode cleanup-safe -DryRun
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode diskmap -Drive Z
```
