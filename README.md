# Time Tracker

A lightweight WPF timesheet logger for Windows, built in PowerShell. Run it, fill in your work, click **Save Entry** — done.

![Time Tracker screenshot placeholder](screenshot.png)

---

## Features

- **Quick entry** — date, time, client, project, and a description in one small window
- **"Now" button** — stamps the current date and time instantly
- **Client & project management** — add clients and their projects on the fly, stored persistently
- **Remembers your last selection** — re-opens with the previous client and project pre-selected
- **Local JSON storage** — all data stays on your machine, no server required

---

## Requirements

| Requirement | Notes |
|---|---|
| Windows | WPF requires Windows (Win 10 / 11 / Server 2016+) |
| PowerShell 5.1+ | Included in Windows by default |
| .NET Framework 4.x | Included in Windows by default |

---

## Getting Started

1. Clone or download this repository.
2. Right-click `TimeTracker.ps1` → **Run with PowerShell**, or launch from a terminal:

```powershell
powershell -ExecutionPolicy Bypass -File "C:\DEV\TimeTracker\TimeTracker.ps1"
```

> If you see a script execution policy error, run the command above with `-ExecutionPolicy Bypass`, or permanently allow local scripts with:
> ```powershell
> Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
> ```

---

## Usage

1. The **date and time** fields are pre-filled with the current moment. Edit them manually or hit **⏱ Now** to reset.
2. Select a **client** from the dropdown, or click **+ Add Client** to create one.
3. Once a client is selected, pick a **project** or click **+ Add Project** to add one to that client.
4. Enter a **description** of the work done.
5. Click **Save Entry** to log the entry, or **Cancel** to discard.

---

## Data Files

All files are created automatically next to the script on first run.

| File | Purpose |
|---|---|
| `clients.json` | Client and project definitions |
| `log.json` | All logged timesheet entries |
| `prefs.json` | Last-used client and project |

### Log entry schema (`log.json`)

```json
[
  {
    "id": "a3f1...",
    "date": "2026-04-02",
    "time": "09:30",
    "client": "Acme Corp",
    "project": "Website Redesign",
    "description": "Built out the new landing page.",
    "logged": "2026-04-02T09:31:00.000+00:00"
  }
]
```

---

## Tips

- **Date format** must be `yyyy-MM-dd` (e.g. `2026-04-02`).
- **Time format** must be `HH:MM` (e.g. `09:30`).
- You can back up or export your data by copying `log.json` — it's plain JSON and easy to import into Excel, a database, or a reporting script.
