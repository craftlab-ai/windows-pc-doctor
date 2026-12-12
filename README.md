# Windows PC Doctor (`windows-pc-doctor`)

[![Landing Page](https://img.shields.io/badge/Landing%20Page-Live%20Demo-C8F542?style=flat&labelColor=121316)](https://marlon-agents.github.io/windows-pc-doctor/)
[![Windows CI](https://github.com/marlon-agents/windows-pc-doctor/actions/workflows/ci.yml/badge.svg)](https://github.com/marlon-agents/windows-pc-doctor/actions/workflows/ci.yml)
[![Windows](https://img.shields.io/badge/OS-Windows%2010%20%2F%2011-0078D6?logo=windows)](https://github.com/marlon-agents/windows-pc-doctor)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B%20%7C%207%2B-5391FE?logo=powershell)](https://github.com/marlon-agents/windows-pc-doctor)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](./LICENSE)

> **[🌐 Live Landing Page](https://marlon-agents.github.io/windows-pc-doctor/)** · **[🎬 Watch 24s Promo Video (HD + Audio)](https://marlon-agents.github.io/windows-pc-doctor/#demo)** · **[🇺🇸 English](#-english)** · **[🇧🇷 Português (BR)](#-português-br)**

An open-source **AI Agent Skill** and standalone **native PowerShell diagnostic toolkit** for Windows 10/11 — **100% local, offline, zero-telemetry, and zero external dependencies**.

<p align="center">
  <a href="./docs/assets/windows-pc-doctor-pt-vertical.mp4" title="Assista ao vídeo curto em Português (BR)">
    <img src="./docs/assets/promo-pt-preview.gif" alt="windows-pc-doctor vídeo curto em Português (BR)" width="360">
  </a>
</p>
<p align="center">
  <em>▲ Vídeo curto em Português (BR) — assista ao <a href="./docs/assets/windows-pc-doctor-pt-vertical.mp4"><code>mp4</code></a> direto no repositório.</em>
</p>

<p align="center">
  <a href="https://marlon-agents.github.io/windows-pc-doctor/#demo" title="Watch the full 24s HD promo video with sound">
    <img src="./docs/assets/promo-preview.gif" alt="windows-pc-doctor 24s launch demo preview" width="820">
  </a>
</p>
<p align="center">
  <em>▲ 24-second launch demo — <a href="https://marlon-agents.github.io/windows-pc-doctor/#demo"><strong>Watch full HD video with sound on the landing page</strong></a> or view <a href="./docs/assets/windows-pc-doctor-promo.mp4"><code>docs/assets/windows-pc-doctor-promo.mp4</code></a> directly in this repo.</em>
</p>

---

## 🇺🇸 English

### Why `windows-pc-doctor`?
When a Windows PC freezes, heats up, runs out of RAM, crashes, or mysteriously fills up drive `C:`, generic scripts often miss the root cause, depend on localized Windows counter names, or make risky registry/file deletions.

`windows-pc-doctor` gives AI coding agents (Antigravity, Claude Code, Codex, Cursor) and power users a **fast, language-independent, read-only-by-default** triage and reversible optimization workflow.

### Key Capabilities
- **Deep Live Triage (`diagnose`, ~5–15s):**
  - **2-sample live metrics (1.5s):** real per-process CPU% (excluding itself), true disk Active `%` (`0–100%`), and **read/write latency (`ms`)**.
  - **Real Memory Pressure:** physical RAM, **Commit Charge %**, `Pages/s` (thrashing), `PoolNonpaged`, `Memory Compression`, RAM slots & board max capacity, and Top 12 apps grouped by **private RAM** (Task Manager metric).
  - **Power, Thermals & GPU:** language-independent `PROCTHROTTLEMAX` decoded from hex to `%` (AC/DC), battery health/wear, ACPI thermal zones (with honest disclosure if sensors are missing/frozen), native Windows **Intel/AMD/NVIDIA GPU** utilization & VRAM + `nvidia-smi`.
  - **Stability & Hardware:** PnP driver errors, pending Windows Update reboot, Fast Startup uptime alert (`>= 7 days`), detailed SSD/HDD **SMART** health (when elevated), and **zero-noise XPath Event Log analysis (last 7 days)** covering CPU throttling (`37`), unexpected shutdowns (`41/86/87`), disk/NVMe/NTFS/Volsnap (`7/11/51/55/129/25`), BSOD (`1001`), `WHEA` (`17/18/19`), GPU resets (`4101/13/14/153`), and app crashes/hangs (`1000/1002`).
- **Fast Disk Space Mapper (`diskmap`, ~8–25s):**
  - Time-bounded **BFS scanner** (never hangs on full SSDs) with automatic pure `.NET` fallback if Win32 `Add-Type` is blocked by EDR/CLM.
  - Instant probes for hidden space hogs: Docker/WSL `*.vhdx`, `Windows Update`, `CBS Logs`, `Installer`, `CrashDumps`, Recycle Bin, and `VSS` Shadow Copies (when Admin).
  - Surfaces the **Top 15 largest individual files (`>= 300 MB`)** and supports secondary drives (`-Drive D`).
- **100% Reversible Startup Management (`startup-audit`, `startup-disable`, `startup-enable`):**
  - Audits `HKCU_Run`, `HKLM_Run`, `HKLM_Run32` (WOW6432Node), User & All-Users Startup folders, `MSIX/Store`, and non-Microsoft `AtLogon` Scheduled Tasks.
  - Uses native Windows `StartupApproved` / `MSIX State` flags (synced with Task Manager). Never deletes keys. Protects antivirus, core drivers, and `OneDrive` by default, and rejects blanket `*` wildcards.
- **Age-Safe Temp Cleanup (`cleanup-safe`):**
  - Previews (`-DryRun`) or cleans only temp files older than **24h** (`-MinAgeHours`) in `%TEMP%`, `%SystemRoot%\Temp` (when Admin), `%LOCALAPPDATA%\CrashDumps`, and optionally the Recycle Bin (`-IncludeRecycleBin`). Reports `[ACCESS DENIED]` explicitly rather than hiding permission errors.

### Repository Structure
```text
windows-pc-doctor/
├── .github/
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.md
│   │   └── feature_request.md
│   └── workflows/
│       └── ci.yml                          # Windows CI: AST, frontmatter & read-only smoke tests
├── docs/                                   # GitHub Pages landing page + promo video assets
│   ├── index.html                          # CraftLab-inspired bilingual landing page (EN / PT-BR)
│   └── assets/
│       ├── windows-pc-doctor-promo.mp4     # 1280x720 HD launch video with procedural audio (-14 LUFS)
│       ├── windows-pc-doctor-pt-vertical.mp4 # 720x1280 PT-BR short video (24s)
│       ├── promo-pt-preview.gif            # Animated README preview (PT-BR short)
│       ├── promo-preview.gif               # Animated README preview
│       ├── promo-poster.jpg                # Video poster & OpenGraph social card
│       └── mark.svg                        # Brand monogram
├── skills/
│   └── windows-pc-doctor/
│       ├── SKILL.md                        # Agent Skill manifest, thresholds & safety rules
│       └── scripts/
│           └── pc_doctor.ps1               # Native PowerShell 5.1+ / 7+ engine
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
├── README.md
└── SECURITY.md
```

### Installation

#### Option 1 — Agent Skills CLI (`npx skills`)
```bash
npx skills add marlon-agents/windows-pc-doctor
```

#### Option 2 — Manual Copy (Any Agent)
Copy `skills/windows-pc-doctor` into your agent's skills directory:
- **Antigravity / Gemini:** `~/.gemini/config/skills/windows-pc-doctor`
- **Universal `.agents`:** `~/.agents/skills/windows-pc-doctor`
- **Claude Code / Codex:** `~/.claude/skills/windows-pc-doctor` or `~/.codex/skills/windows-pc-doctor`

Then ask your agent:
> *"My Windows PC is lagging and fans are loud — run a full diagnostic."*  
> *"Map what is filling up my C: drive."*

#### Option 3 — Standalone PowerShell (No Agent Required)
```powershell
# 1. Full read-only diagnostic
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode diagnose

# 2. Map disk usage on C: (or pass -Drive D)
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode diskmap

# 3. Audit all startup items
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode startup-audit

# 4. Preview disabling heavy startup apps (always run -DryRun first!)
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode startup-disable -Preset Heavy -DryRun

# 5. Disable or re-enable specific items (100% reversible)
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode startup-disable -Names "Discord,Spotify" -DryRun
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode startup-enable -Names "Discord,Spotify"

# 6. Preview safe temp cleanup (> 24h)
powershell -NoProfile -ExecutionPolicy Bypass -File .\skills\windows-pc-doctor\scripts\pc_doctor.ps1 -Mode cleanup-safe -DryRun
```

### Security, Privacy & Privileges
- **100% offline:** zero telemetry, zero network requests, zero third-party binaries.
- **Read-only by default:** `diagnose`, `diskmap`, and `startup-audit` make zero system changes.
- **Standard User vs. Administrator:** runs cleanly without elevation; when run elevated, unlocks SMART wear/NVMe temps, VSS Shadow Copy sizing, `C:\Windows\Temp` cleanup, and `HKLM` startup toggles.
- See [SECURITY.md](./SECURITY.md) for the full threat model and safety guarantees.

---

## 🇧🇷 Português (BR)

### O que é a skill `windows-pc-doctor`?
Skill de agente de IA + script PowerShell nativo (**100% local, sem rede e sem dependências**) para diagnosticar travamentos, lentidão, superaquecimento, pressão real de RAM, crashes/BSOD, disco lotado e inicialização pesada no Windows 10/11 — independente do idioma do Windows.

### Instalação Rápida
```bash
npx skills add marlon-agents/windows-pc-doctor
```
Ou copie `skills/windows-pc-doctor` para a pasta de skills do seu agente (`~/.gemini/config/skills/`, `~/.agents/skills/`, `~/.claude/skills/`, `~/.codex/skills/`).

### Modos Disponíveis (`pc_doctor.ps1`)
| Modo | O que faz |
| :--- | :--- |
| `diagnose` | Triagem completa em ~5–15s: hardware, slots RAM, Commit/Pages/s, 2 amostras de CPU e latência de disco (ms), `PROCTHROTTLEMAX` em `%`, GPU nativa (Intel/AMD/NVIDIA), drivers PnP, Event Log via XPath (7 dias: throttling, BSOD, WHEA, disco, GPU e crashes) e inicialização ativa. |
| `diskmap` | Mapeamento rápido em BFS com teto global (`-MaxTotalSec 22`), fallback `.NET` automático, sonda de `*.vhdx` (Docker/WSL), `Windows Update`, `Installer`, `CrashDumps`, Lixeira/VSS e **Top 15 maiores arquivos individuais (`>= 300 MB`)**. |
| `startup-audit` | Audita `HKCU_Run`, `HKLM_Run`, `HKLM_Run32`, pastas Startup (usuário/global), `MSIX` e tarefas agendadas de logon. |
| `startup-disable` / `startup-enable` | Desativa e reativa de forma **100% reversível** (`StartupApproved` / `MSIX State`). Protege antivírus, drivers essenciais e `OneDrive` por padrão; sempre use `-DryRun` antes. |
| `cleanup-safe` | Simula (`-DryRun`) ou limpa apenas temporários antigos (`> 24h`), `CrashDumps` e opcionalmente a Lixeira (`-IncludeRecycleBin`). |

---

## License
Distributed under the [MIT License](./LICENSE).

