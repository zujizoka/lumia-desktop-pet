<div align="center">

<img src="icon.png" alt="Lumia Desktop Pet Icon" width="112"/>

# ✨ Lumia Desktop Pet

**A native Windows 11 3D/2D Anime Desktop Companion powered by Godot 4.7.2 & Local LLMs (LM Studio · Qwen3.5-9B)**

[🇻🇳 Tiếng Việt](README.md) &nbsp;|&nbsp; 🇬🇧 **English** &nbsp;|&nbsp; [🇯🇵 日本語](README.ja.md)

<br/>

[![Download v0.1](https://img.shields.io/badge/Download-v0.1%20Windows%2011-EC4899?style=for-the-badge&logo=github&logoColor=white)](https://github.com/zujizoka/lumia-desktop-pet/releases/latest)
[![Godot Engine](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Platform](https://img.shields.io/badge/Platform-Windows%2011-0078D6?style=for-the-badge&logo=windows11&logoColor=white)](#)
[![Local AI](https://img.shields.io/badge/Local%20AI-LM%20Studio%20%7C%20Qwen3.5--9B-8A2BE2?style=for-the-badge)](#)
[![Languages](https://img.shields.io/badge/Code-GDScript%20%2B%20C%23%20Win32-2E8B57?style=for-the-badge)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-F59E0B?style=for-the-badge)](LICENSE)

<br/>

<img src="docs/images/outfits_showcase.png" alt="Lumia 3D Outfits & Expressions Showcase" width="92%"/>

*Three unified outfits (`Casual`, `Pajama`, `Winter`) sharing a single Humanoid 3D skeleton with real-time hair, skirt, and scarf physics in Godot 4.7.2.*

</div>

---

## 🌟 Key Features

| Category | Details |
| :--- | :--- |
| **🎨 VRoid Hybrid 3D + Static 2D Mode** | Unified [`lumia_3d.glb`](assets/models/lumia_3d.glb) model featuring **3 swappable outfits** on one Humanoid rig, **23 smoothly blended animations** (`AnimationTree`), **15 `SpringBoneSimulator3D` physics chains** (silver bob hair, ahoge, pleated skirt, winter scarf tail), cursor-tracking `LookAtModifier3D`, facial BlendShapes, natural auto-blinking, and lip-sync. Instant 1-click toggle between **3D** and **static 2D** modes. |
| **🪟 Tear-Free Windows 11 Desktop Interaction** | Uses native DWM click-through (`WS_EX_LAYERED \| WS_EX_TRANSPARENT`) instead of legacy GDI `SetWindowRgn` — **zero slicing, zero clipped limbs, zero motion ghosting at 60 FPS**. Lumia detects Z-ordered open windows, climbs onto titlebars, dangles her legs, rides smoothly when you drag a window, and falls safely back to the taskbar if the window closes. |
| **🖱️ Safe Cursor Hugging & Drag-and-Drop** | Runs over and hugs right next to your mouse cursor for `12–18 seconds` while staying **100% click-through** and **never moving or hijacking your mouse cursor**. Shake your mouse left-right quickly to make her dizzy and let go immediately. Drag & drop **images, folders, or files** directly onto Lumia to inspect them. |
| **⤢ Live On-Screen Resize (`50% – 220%`)** | Click **`⤢`** to open a visual 4-corner resize frame around Lumia (drag any corner/top edge or scroll mouse wheel) and press **`✓ Confirm`** to save your preferred scale persistently. |
| **🧠 Autonomous Local LLM Brain + 3-Tier Memory** | Connects to **LM Studio** (`/v1/chat/completions`, default `qwen3.5-9b`), decides her own actions, emotions, and outfit changes (`[action] [emotion] [outfit]`) based on time of day and active Windows apps, with an automatic local fallback state machine if LM Studio is offline. Persistent 3-tier memory (`pinned_memory`, `core_memory`, recent chat history + auto-backup). |
| **💬 Floating Chat Bar, Wardrobe, Vision & Voice** | Independent draggable chat bar with 25-second auto-collapse, built-in **Wardrobe (`👗`)**, live **AI Settings (`⚙`)**, screen/image vision (`VisionManager`), and optional offline speech (`Whisper STT` + `Piper TTS`). |

---

## 🖼️ Desktop Interaction Previews

<div align="center">

<img src="docs/images/desktop_interactions.png" alt="Lumia Cursor Hugging & Live Resize Overlay" width="92%"/>

*Left: Lumia hugging the mouse cursor at 148% with tear-free DWM click-through · Right: Interactive `⤢` Resize Overlay with instant confirmation.*

<br/>

<img src="docs/images/animations_preview.png" alt="Lumia 3D Desktop Animations" width="92%"/>

*Three custom 3D desktop interaction animations: window climbing (`climb`), ledge sitting (`ledge_sit`), and cursor hugging (`hug_cursor`).*

</div>

---

## 🏗️ Architecture

```mermaid
flowchart LR
    subgraph W11["Windows 11 Desktop"]
        Sensor["desktop_sensor.exe<br/>(Win32 DWM + Microsoft UIA)"]
        Apps["App Windows / Desktop Icons /<br/>Cursor / File Drag & Drop"]
    end

    subgraph Godot["Lumia Desktop Pet (Godot 4.7.2)"]
        DWM["DesktopWorldMonitor<br/>(60 FPS Cursor + UDP)"]
        Main["LumiaMain<br/>(WS_EX_TRANSPARENT + UI)"]
        Pet["PetBehavior<br/>(State Machine + Physics)"]
        View3D["Lumia3DController (3D)<br/>& PetAnimator (2D)"]
        Mem["MemoryManager<br/>(3-Tier JSON + Backup)"]
        UI["FloatingChatBar · Wardrobe<br/>ResizeOverlay · SpeechBubble"]
    end

    subgraph LocalAI["Local AI (Offline / Self-Hosted)"]
        LLM["LM Studio API<br/>(Qwen3.5-9B + Vision)"]
        Voice["Whisper STT +<br/>Piper TTS"]
    end

    Apps --> Sensor
    Sensor <-->|Localhost UDP| DWM
    DWM --> Main
    DWM --> Pet
    Main <--> UI
    Main <--> Pet
    Pet --> View3D
    Main <--> Mem
    Main <-->|OpenAI-Compatible HTTP| LLM
    Main <--> Voice
```

---

## 🚀 Quick Start

### Requirements
- **Windows 11** (64-bit)
- **Godot Engine 4.7.2** ([Download here](https://godotengine.org/download/))
- *(Optional)* **LM Studio** running a Local Server at `http://localhost:1234` with **`qwen3.5-9b`** (or any OpenAI-compatible local model)

### Run the App
1. **Clone the repository:**
   ```bash
   git clone https://github.com/zujizoka/lumia-desktop-pet.git
   cd lumia-desktop-pet
   ```
2. **Open in Godot 4.7.2:**
   - Click **Import** → select `project.godot`.
   - Wait a few seconds for Godot to finish importing `assets/models/lumia_3d.glb`.
3. **Press `F5` to launch!**
   - Lumia appears directly on your taskbar with a fully transparent, borderless, always-on-top overlay.
   - Even with LM Studio closed, Lumia remains lively using her local autonomous state machine.

### *(Optional)* Offline Voice Setup (Whisper STT + Piper TTS)
Large offline speech models (`60 – 181 MB`) are excluded from git via [`.gitignore`](.gitignore). To enable offline microphone input and TTS playback:
- Place `whisper-cli.exe` and a GGML model (e.g. `ggml-small-q5_1.bin`) inside `tools/whisper/`.
- Place `piper.exe` and a Piper ONNX voice model (+ `.json`) inside `tools/piper/`.

---

## 🎮 Controls & Interactions

| Action | Behavior |
| :--- | :--- |
| **Quick Left-Click on Lumia** | Headpat (`happy`); pat 3 times in a row to trigger a blushing combo (`shy`) |
| **Left-Click & Drag** | Pick Lumia up and move her anywhere; drop her above an open window to land on its titlebar |
| **Right-Click on Lumia** | Open quick menu (**3D/2D**, **`⤢` Resize**, **Wardrobe**, quick chat, **Quit**) |
| **`⤢` Button (Chat Bar / Menu)** | Open interactive 4-corner resize overlay (`50% – 220%`; `Enter` to confirm, `Esc` to cancel) |
| **Shake Mouse While Hugged** | Makes Lumia dizzy (`dizzy`) and release the cursor immediately |
| **Drag & Drop Files onto Lumia** | Images attach straight to `VisionManager` for AI Q&A; folders report their name and contents |
| **`⚙` Settings Button** | Edit LM Studio URL/Model, System Prompt, toggle window climbing, cursor hugging, desktop icons, or **Do Not Disturb (DND)** |

### Adding Custom 2D Outfits
Create a new folder at `assets/outfits/<outfit_name>/` with at least `idle.png` (`320×320`, transparent background), then click **↻** in the **Wardrobe (`👗`)** — it is automatically detected at runtime.

---

## 📁 Project Structure

```text
lumia-desktop-pet/
├── assets/
│   ├── models/lumia_3d.glb          # Unified VRoid Hybrid 3D model (3 outfits · 23 anims · 15 SpringBones)
│   └── outfits/{casual,pajama,winter}/  # Static 2D sprites & Wardrobe thumbnails
├── scenes/                          # main.tscn, lumia_3d_view.tscn, floating_chat_bar.tscn, ...
├── scripts/
│   ├── main.gd                      # Overlay window, DWM click-through, file drop & orchestration
│   ├── pet_behavior.gd              # Autonomous state machine, window climbing, cursor hug & gravity
│   ├── lumia_3d_controller.gd       # 3-layer 3D rig (AnimationTree, SpringBone, LookAt, BlendShapes)
│   ├── desktop_world_monitor.gd     # Win32 DWM/UIA telemetry & WS_EX_TRANSPARENT controller
│   ├── resize_overlay.gd            # Interactive 50%–220% drag-to-resize overlay + confirmation bar
│   ├── floating_chat_bar.gd         # Standalone chat bar, Wardrobe (👗), and AI Settings (⚙)
│   ├── ai_client.gd                 # LM Studio OpenAI-compatible HTTP client + Vision + tag parser
│   ├── memory_manager.gd            # Persistent JSON config & 3-tier memory with auto-backup
│   ├── vision_manager.gd            # Screen capture & JPEG base64 encoding for multimodal LLMs
│   ├── voice_manager.gd             # Offline Whisper STT & Piper TTS pipeline
│   └── ...
├── shaders/                         # anime_cel.gdshader & pet_2d_outline.gdshader
├── tests/test_smoke.gd              # Comprehensive headless automated test suite (Godot 4.7.2)
├── tools/
│   ├── DesktopSensorHelper.cs       # Native Windows 11 sensor (DWM + UI Automation + WS_EX_TRANSPARENT)
│   ├── ActiveWindowHelper.cs        # Active foreground app awareness
│   ├── ScreenCaptureHelper.cs       # Fast screen snapshot helper
│   └── vroid_014/                   # Blender 5.2 hybrid assembly & 23-animation export script
├── LICENSE                          # MIT License
└── project.godot
```

---

## 🧪 Automated Testing & Building Native Helpers

### Run Headless Smoke Tests
```powershell
godot_console.exe --headless --path "." --script "res://tests/test_smoke.gd"
```

### Rebuild `desktop_sensor.exe` (Built-in Windows 11 .NET Framework C# Compiler)
```powershell
& "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ `
  /out:"tools\desktop_sensor.exe" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationClient.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationTypes.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\WindowsBase.dll" `
  "tools\DesktopSensorHelper.cs"
```

---

## 📄 License

This project is released under the **[MIT License](LICENSE)** — see [LICENSE](LICENSE) for full details.

> **Third-Party Notice:**
> - All GDScript, C#, shader, and automation source code in this repository is licensed under the MIT License.
> - Base character assets were created with **VRoid Studio**; optional local AI tools (**LM Studio**, **Qwen3.5**, **whisper.cpp**, **Piper TTS**) are subject to their respective licenses.
