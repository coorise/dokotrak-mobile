# DokoTrak Projects Manager — Admin Guide (`com.iautec.dokotrak.manager`)

This guide walks IAUTEC administrators and deployment engineers through **DokoTrak Projects Manager** — the standalone desktop multi-workspace and licensing suite used to prepare, index, test, and ship ready-to-import customer bundles (`.dokotrak`) alongside signed activation keys (`DKTK-...`).

---

## 1. Prerequisites & Launching

### Prerequisites
- Flutter SDK `>= 3.50.0` (channel `stable`)
- **Windows**: Visual Studio 2022 (*Desktop development with C++*) + `nuget.exe` on `PATH` (required by `flutter_tts`).
- **macOS / Linux**: Standard Flutter desktop toolchain (`xcode` or `clang`/`cmake`/`ninja`/`gtk3`).

### Run or Build Locally
```bash
# Run on Windows (or replace with -d macos / -d linux)
flutter run -d windows -t lib/main_manager.dart

# Build standalone Windows release (outputs dokotrak_manager.exe)
# PowerShell:
$env:DOKOTRAK_BINARY_NAME="dokotrak_manager"; flutter build windows --release -t lib/main_manager.dart

# Build standalone Linux / macOS releases (Bash)
DOKOTRAK_BINARY_NAME=dokotrak_manager flutter build linux --release -t lib/main_manager.dart
flutter build macos --release -t lib/main_manager.dart
```

### Desktop Build Output Locations

| Platform | Debug Output Path | Release Output Path | Packaging Notes |
|---|---|---|---|
| **Windows (x64)** | `build/windows/x64/runner/Debug/` | `build/windows/x64/runner/Release/` | Ship the **entire folder** (`dokotrak_manager.exe`, `data/`, and all `.dll`s including `flutter_windows.dll` & `llamadart.dll`). |
| **Linux (x64)** | `build/linux/x64/debug/bundle/` | `build/linux/x64/release/bundle/` | Ship the **entire `bundle/` folder** (`dokotrak_manager`, `data/`, `lib/`). |
| **macOS** | `build/macos/Build/Products/Debug/dokotrak.app` | `build/macos/Build/Products/Release/dokotrak.app` | Distribute the `.app` bundle or wrap in a `.dmg`. |

---

## 2. Overview Dashboard

When you launch **DokoTrak Projects Manager**, the **Overview Dashboard** gives you a single-pane view of all customer projects:

- **KPI Cards**: Total Customer Workspaces & Catalogs, Total Instruments & Attached Documents, Active Licenses in Registry, and Shared Local GGUF Models Cache status.
- **Quick Actions**: Create a Customer Workspace, Issue a License Key, Export all workspaces as `.workspaces.dokotrak`, or Import a global suite archive.
- **Recent Workspaces & Recent License Keys**: Jump straight into your latest customer projects or copy recently issued keys.

![DokoTrak Projects Manager — Overview Dashboard](../assets/images/11_manager_overview.png)

---

## 3. Managing Customer Workspaces

Navigate to **Workspaces** in the left sidebar to manage every enterprise client in complete isolation. Each workspace has its own `ToStore` NoSQL + NGH vector database, uploaded PDF/DOCX/CSV documents, instrument photos, and AI preferences under:

```text
<Documents>/dokotrak_manager/workspaces/<workspace-id>/
├── db/                    # Isolated ToStore NoSQL + 256-dim vector index
├── data/
│   ├── files/             # Uploaded customer manuals & datasheets
│   ├── images/            # Instrument banner & carousel images
│   └── backups/           # Local .dokotrak exports
└── workspace_prefs.json   # Workspace-scoped AI, RAG & UI preferences
```

### Creating or Importing a Customer Workspace
1. Click **New Workspace** (or **Import .dokotrak** to ingest an existing customer backup directly).
2. Enter the **Customer / Enterprise Name**, **Workspace / Plant Name**, and optional **Description**.
3. Optionally check **Pre-populate with sample industrial demo data** or attach an initial `.dokotrak` bundle.
4. Click **Create Workspace**.

![Customer Workspaces List](../assets/images/12_manager_workspaces.png)

---

## 4. Working Inside a Customer Workspace

Click **Enter Workspace** on any customer card to open the **exact DokoTrak single-workspace interface** (Home, Semantic Search, AI Chat, Profile, and 4-tab Settings) scoped strictly to that customer's isolated data.

A persistent **Admin Breadcrumb Bar** stays pinned at the top so you can:
- Return to the manager via **← Back to Workspaces** (automatically syncing instrument/catalog/doc counts).
- **Import `.dokotrak`** into the current workspace.
- **Export `.dokotrak`** once you finish indexing and testing AI responses, producing a single portable file to ship to the customer.

![Inside an Isolated Customer Workspace](../assets/images/13_manager_workspace_editor.png)

### Managing Catalogs, Instruments & Bulk Import (CSV / Excel `.xlsx`)
1. Open the workspace **Settings** (gear icon, top-right) → **Catalogs & Instruments**.
2. Switch between **Instruments** and **Catalogs** sub-tabs, filter/search, or click **+ Create** to add items individually with banner images, gallery carousels, and PDF/DOCX manuals.

![Workspace Settings — Catalogs & Instruments](../assets/images/14_manager_workspace_settings.png)

3. Click **Bulk** (available on **both** the Instruments and Catalogs sub-tabs) to open the **Bulk Import** screen:
   - **CSV / Excel (`.xlsx`)**: Pick a `.csv` or `.xlsx` file directly. Extra spreadsheet columns (e.g., `PLC_Address`, `Range`, `Manufacturer`, `SIL_Rating`) are automatically stored inside `fields`.
   - **Paste CSV**: Paste RFC-4180 CSV text (comma or semicolon delimited, with optional JSON `fields`), or click **Fill Example** / **CSV Template** (top-right).
   - **Manual Rows**: Add rows inline in a quick table.
   - Click **Parse & Preview** → inspect row fields → **Import Items**. Missing catalogs referenced by instruments are auto-created, and all imported instruments are automatically indexed into the workspace's RAG vector database.

![Bulk Import — CSV & Excel (.xlsx)](../assets/images/14_manager_bulk_import.png)

### Recommended Admin Delivery Workflow
1. Create a workspace for the customer (e.g. `Sonatrach — Unit 14`).
2. Bulk-import their catalogs & instruments via `.xlsx` or `.csv`, attach PDF/DOCX manuals & schematics, and click **Re-index All Docs (RAG)**.
3. Configure their preferred AI model (local GGUF via the shared cache or external OpenAI-compatible endpoint) and test sample industrial queries in **AI Chat**.
4. Click **Export `.dokotrak`** in the top bar and deliver the file to the customer along with their license key. On their mobile/desktop app, they simply tap **Restore from `.dokotrak` Backup** on first launch (or in Settings → Backup & Data) and are immediately ready to work offline.

---

## 5. License Key Manager (GUI)

Navigate to **Licenses** in the left sidebar to replace the terminal CLI (`tool/license_keygen.dart`) with a full visual registry:

- **Generate License**: Choose **Customer / Enterprise**, optionally link to a **Workspace**, select duration (**Days** with 30d/90d/365d presets, **Specific Date (UTC)**, or **Perpetual / Unlimited**), set a **Batch Count (1–50)**, and add invoice/contact notes. Single generated keys are automatically copied to your clipboard.
- **Verify Any Activation Key**: Paste any `DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX` key to inspect its cryptographic validity, expiration date, and serial hex.
- **Registry Management**: Search and filter by `All`, `Active`, `Perpetual`, `Expired`, or `Revoked`; copy keys in one click; revoke/restore records; or click **Export CSV** for billing/audit logs.

![License Key Manager GUI](../assets/images/15_manager_licenses.png)

---

## 6. Global Manager Settings & `.workspaces.dokotrak` Suite Backup

Navigate to **Settings** in the left sidebar to configure global Projects Manager options:

- **Global Workspaces Backup & Restore (`.workspaces.dokotrak`)**:
  - **Export `.workspaces.dokotrak`**: Packs *all* customer workspaces (databases, uploaded docs, images, workspace preferences) plus the complete license registry into a single portable archive (excluding heavy `.gguf` model weights to keep backups fast and compact).
  - **Restore `.workspaces.dokotrak`**: Restores your entire multi-workspace admin environment on a new workstation in one click.
- **Shared Local GGUF Models Cache**: Enabled by default (`<Documents>/dokotrak_manager/shared_models/`) so you download `LFM3-VL-2B` or `Qwen3-Embedding` once and reuse it across every customer workspace.
- **Appearance & Language**: Switch between Dark/Light themes and EN/FR localization.

![Global Manager Settings & Suite Backup](../assets/images/16_manager_settings.png)
