# DokoTrak — Customer Hands-On User Guide

Welcome to **DokoTrak**, your 100% offline industrial instrumentation catalog, technical document RAG assistant, and local AI companion. Everything runs directly on your phone or desktop with no external server required.

---

## 1. License Activation (First Launch)

When you open DokoTrak for the first time (or when a time-limited license expires), the **DokoTrak Activation** screen appears.

1. Enter or paste the activation code provided by IAUTEC (`DKTK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`).
2. Tap **Activate License**.
3. You can view your license validity or enter a renewed key anytime in **Settings → Preferences → DokoTrak License**.

![License Activation Screen](../assets/images/01_license_activation.png)

---

## 2. Getting Started & Restoring a Backup

On first-time setup, the 3-step onboarding wizard guides you through:

1. **Welcome & Optional Restore**: If you already have a `.dokotrak` backup bundle from another device, tap **Restore .dokotrak File** to restore all catalogs, instruments, documents, and chats immediately.
2. **Configure AI Models**: Download the recommended on-device Vision-Language model (**`LiquidAI/LFM3-VL-2B-GGUF`** with `mmproj`), a lightweight Text-Only model, and the **`LiquidAI/d1-omni-600M-GGUF`** Orchestrator — or pick `.gguf` files already on your device. You can also skip and configure models later in Settings.
3. **Initialize Workspace**: Start with the sample industrial instrumentation dataset or an empty workspace.

![Onboarding Welcome](../assets/images/02_onboarding.png)

---

## 3. Home — Exploring Catalogs & Instruments

The **Home** tab gives you instant access to your entire local equipment database:

- **Top Navbar**: Brand logo (`DokoTrak`), **Search** bar (opens Semantic Search), **Day/Night theme** toggle, **`EN`/`FR` language** switcher, and **Settings** gear.
- **Catalogs**: Filter instruments by category and switch between horizontal chips or grid layout.
- **Featured Instruments**: Quick-access carousel showing TAGs, PLC addresses, and RAG index status.
- **Instruments List/Grid**: Sort by Newest, Name A–Z, or Z–A, and toggle between 2-column Grid and compact List views.

![Home Screen](../assets/images/03_home.png)

---

## 4. Semantic & Instant Search

Tap the **Search...** pill in the top navbar to open the **Semantic Search Modal**:

- **Auto-Suggestions**: Matching instruments appear immediately as you type a TAG (`14 PDT 0901A`), PLC address (`%I10.0`, `PIW256`), or keyword.
- **Semantic Search**: Tap **Semantic Search** (or the sparkle button) to run hybrid vector + lexical search across all instruments and indexed PDF/DOCX/CSV documents.
- Tap any result to jump straight to its **Instrument Detail** page.

![Semantic Search Modal](../assets/images/04_semantic_search.png)

---

## 5. Instrument Details, Image Carousel & Documents

Tapping any instrument opens its complete technical sheet:

- **Image Carousel**: Swipe through the Main banner image and additional gallery photos, or tap **Add Main Image** / the top-right photo icon to attach photos from your device.
- **Ask AI about this instrument**: One-tap button that opens AI Chat pre-loaded with a technical query about this instrument.
- **Specifications**: Tap any specification row (`TAG`, `ADRESS`, `CARTE`, `DEVICE`, `REPERE`, etc.) to copy its value to the clipboard.
- **Attached Documents**: Tap **Upload** to attach PDFs, Word `.docx`, Markdown, CSV, or text datasheets. Attached documents are automatically parsed and indexed for RAG. Tap the eye icon to preview extracted text.

![Instrument Detail Screen](../assets/images/05_instrument_detail.png)

---

## 6. Local AI Agent Chat

The **AI Chat** tab provides a full offline conversational assistant:

- **Header**: Tap the history button to manage conversations (Pin, Rename, Delete), tap the **session title** to rename the current chat, or tap the **blue `+` button** to start a new chat.
- **Model, Reasoning & Context Bar**:
  - Switch between installed local models (or External OpenAI API) directly inside the chat.
  - Toggle **`Fast`** vs **`Think`** reasoning per session.
  - Monitor live context window usage (`Ctx used / max (%)`) and trigger manual compaction if needed.
- **Smart Orchestrator**: Casual greetings (`"Hi"`) bypass RAG for fast direct answers, while industrial TAGs, PLC addresses, or document questions automatically retrieve only the relevant instruments or RAG excerpts.
- **Clickable Citations & Message Controls**:
  - Tap any **instrument tag** to open its detail page, or any **document tag** to consult its content.
  - Every message shows its **token count & elapsed time** on the bottom-left.
  - Tap the **pencil icon** on any of your previous messages to edit and resend (clearing subsequent messages).
  - Use the **paperclip** to embed a document scoped to the current chat, the **image icon** (enabled automatically when a Vision model is active) to analyze schematics/photos, and the **microphone** for voice input.

![AI Chat Screen](../assets/images/06_ai_chat.png)

---

## 7. Profile & Local Workspace Overview

The **Profile** tab lets you personalize your local engineer profile (tap the avatar to set a photo, or the pencil icon to edit Name, Role, and Organization), inspect workspace KPIs (`Catalogs`, `Instruments`, `RAG Chunks`, `Storage Used`), and trigger one-tap **Backup** or **Restore**.

![Profile Screen](../assets/images/07_profile.png)

---

## 8. Settings Hub

Tap the **Settings** gear in the top-right navbar to manage all aspects of DokoTrak across 4 tabs:

### 8.1 Catalogs & Instruments
Switch between dedicated **Instruments** and **Catalogs** sub-tabs, each with its own search bar, filters, sort controls, List/Grid toggle, Bulk CSV Import, RAG Re-index, and full Create/Edit forms (including Main + Carousel images, document uploads, and dynamic Key-Value specs).

![Settings Catalogs and Instruments](../assets/images/08_settings_catalogs.png)

### 8.2 AI Models & Hugging Face GGUF Explorer
Switch between **Local (`LlamaDart`)** and **External OpenAI-Compatible API** (Ollama, LM Studio, OpenAI, Groq, etc.). Tap **Hugging Face GGUF** to search and download models with filters for **Vision (VL)**, **Text LLM**, **Embedding**, **STT**, **TTS**, **Decision**, **Sort by Date/Trending**, and **Parameter Size (`≤ 1B`–`≤ 7B`)**, complete with **Pause / Resume** and live download speed.

![Settings AI Models](../assets/images/09_settings_models.png)

### 8.3 Preferences (License, Default Roles, Inference & RAG)
- **DokoTrak License**: View your active key, serial, expiration date, and update your key before expiry.
- **Default Models by Role**: Assign your default Vector Embedding, Text-Only LLM, Vision (VL) LLM, STT, TTS, and Decision/Routing models.
- **Context Window & Auto-Compaction**: Enter any context size (no 8K cap) or use `4K`–`128K` presets, and configure the Auto-Compaction threshold percentage.
- **LlamaDart Runtime Parameters**: Tune CPU Threads, GPU Layers, Flash Attention, KV Cache Quantization (`Q8_0`/`Q4_0`/`F16`), Batch Size, Memory Mapping (`mmap`), Thinking Mode & Reasoning Budget, Hugging Face Access Token, and your Custom System Prompt.

![Settings Preferences](../assets/images/10_settings_preferences.png)

### 8.4 Backup & Data
Export your entire workspace (database, preferences, documents, and images) into a portable `.dokotrak` file, restore from any `.dokotrak` bundle, and inspect local storage usage.
