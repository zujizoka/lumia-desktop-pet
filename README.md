<div align="center">

<img src="icon.png" alt="Lumia Desktop Pet Icon" width="112"/>

# ✨ Lumia Desktop Pet

**Trợ lý thú cưng Anime 3D/2D chạy nổi trên Windows 11, điều khiển bằng AI cục bộ (LM Studio · Qwen3.5-9B)**

🇻🇳 **Tiếng Việt** &nbsp;|&nbsp; [🇬🇧 English](README.en.md) &nbsp;|&nbsp; [🇯🇵 日本語](README.ja.md)

<br/>

[![Download v0.1](https://img.shields.io/badge/Download-v0.1%20Windows%2011-EC4899?style=for-the-badge&logo=github&logoColor=white)](https://github.com/zujizoka/lumia-desktop-pet/releases/latest)
[![Godot Engine](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Platform](https://img.shields.io/badge/Platform-Windows%2011-0078D6?style=for-the-badge&logo=windows11&logoColor=white)](#)
[![Local AI](https://img.shields.io/badge/Local%20AI-LM%20Studio%20%7C%20Qwen3.5--9B-8A2BE2?style=for-the-badge)](#)
[![Languages](https://img.shields.io/badge/Code-GDScript%20%2B%20C%23%20Win32-2E8B57?style=for-the-badge)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-F59E0B?style=for-the-badge)](LICENSE)

<br/>

<img src="docs/images/outfits_showcase.png" alt="Lumia 3D Outfits & Expressions Showcase" width="92%"/>

*3 bộ trang phục tích hợp chung 1 bộ xương 3D (`Casual`, `Pajama`, `Winter`) cùng hệ thống vật lý tóc, váy, khăn đông thời gian thực trên Godot 4.7.2.*

</div>

---

## 🌟 Điểm nổi bật

| Nhóm tính năng | Chi tiết |
| :--- | :--- |
| **🎨 Nhân vật 3D VRoid Hybrid + 2D Tĩnh** | Mô hình thống nhất [`lumia_3d.glb`](assets/models/lumia_3d.glb) gồm **3 bộ đồ** dùng chung 1 bộ xương Humanoid, **23 hoạt ảnh pha trộn mượt** (`AnimationTree`), **15 chuỗi `SpringBoneSimulator3D`** (tóc bạc, ahoge, váy xếp ly, đuôi khăn đông), `LookAtModifier3D` dõi theo con trỏ chuột, BlendShapes biểu cảm + tự chớp mắt + nhép miệng lip-sync. Chuyển đổi 1 bấm giữa **3D** và **2D ảnh tĩnh**. |
| **🪟 Tương tác Windows 11 không giật/cắt hình** | Xuyên chuột thuần DWM (`WS_EX_LAYERED \| WS_EX_TRANSPARENT`) thay cho `SetWindowRgn` GDI cũ — **không xé khung, không cắt tay, không bóng mờ ở 60 FPS**. Lumia tự leo & ngồi đung đưa chân trên thanh tiêu đề cửa sổ, trượt theo khi kéo cửa sổ và giật mình rơi xuống taskbar nếu cửa sổ đóng. |
| **🖱️ Ôm con trỏ chuột & Kéo-thả tệp** | Đuổi theo và bám ôm sát mũi tên chuột trong `12–18 giây`, click vẫn xuyên 100% xuống ứng dụng phía dưới, **không bao giờ tự di chuyển chuột của bạn**; lắc nhanh chuột để bé chóng mặt nhả tay ngay. Kéo-thả trực tiếp **ảnh / thư mục / tệp** vào người Lumia để bé xem ảnh hoặc đọc danh sách thư mục. |
| **⤢ Thu phóng trực tiếp trên màn hình** | Bấm nút **`⤢`** để mở khung kéo 4 góc / cuộn chuột (`50% – 220%`), xem kích thước thật theo thời gian thực rồi bấm **`✓ Xác nhận`** lưu vĩnh viễn. |
| **🧠 Não AI tự hành + Ký ức 3 tầng** | Tự kết nối **LM Studio** (`/v1/chat/completions`, hỗ trợ `qwen3.5-9b`), tự suy nghĩ theo giờ giấc & ứng dụng đang mở (`[action] [emotion] [outfit]`), tự động chuyển sang State Machine cục bộ khi tắt LM Studio. Lưu ký ức bền vững (`pinned_memory`, `core_memory`, lịch sử gần nhất + bản sao lưu tự động). |
| **💬 Thanh Chat Nổi, Tủ đồ, Vision & Voice** | Thanh chat độc lập kéo thả tự do, tự thu gọn sau 25s, tích hợp sẵn **Tủ đồ (`👗`)**, **Cài đặt AI (`⚙`)**, chụp màn hình/đính kèm ảnh (`VisionManager`) và trò chuyện giọng nói tiếng Việt offline (`Whisper STT` + `Piper TTS`). |

---

## 🖼️ Xem trước tương tác Desktop

<div align="center">

<img src="docs/images/desktop_interactions.png" alt="Lumia Cursor Hugging & Live Resize Overlay" width="92%"/>

*Trái: Lumia ôm sát mũi tên chuột ở 148% với xuyên chuột DWM không cắt hình · Phải: Khung kéo thu phóng trực tiếp `⤢` kèm thanh xác nhận.*

<br/>

<img src="docs/images/animations_preview.png" alt="Lumia 3D Desktop Animations" width="92%"/>

*3 hoạt ảnh tương tác desktop 3D chuyên biệt: leo mép cửa sổ (`climb`), ngồi vắt vẻo đung đưa chân (`ledge_sit`) và ôm con trỏ chuột (`hug_cursor`).*

</div>

---

## 🏗️ Kiến trúc hệ thống

```mermaid
flowchart LR
    subgraph W11["Windows 11 Desktop"]
        Sensor["desktop_sensor.exe<br/>(Win32 DWM + Microsoft UIA)"]
        Apps["Cửa sổ / Icon Desktop /<br/>Con trỏ chuột / Kéo-thả tệp"]
    end

    subgraph Godot["Lumia Desktop Pet (Godot 4.7.2)"]
        DWM["DesktopWorldMonitor<br/>(60 FPS Cursor + UDP)"]
        Main["LumiaMain<br/>(WS_EX_TRANSPARENT + UI)"]
        Pet["PetBehavior<br/>(State Machine + Physics)"]
        View3D["Lumia3DController (3D)<br/>& PetAnimator (2D)"]
        Mem["MemoryManager<br/>(3-Tier JSON + Backup)"]
        UI["FloatingChatBar · Wardrobe<br/>ResizeOverlay · SpeechBubble"]
    end

    subgraph LocalAI["AI Cục Bộ (Offline / Local)"]
        LLM["LM Studio API<br/>(Qwen3.5-9B + Vision)"]
        Voice["Whisper STT +<br/>Piper TTS (vi_VN)"]
    end

    Apps --> Sensor
    Sensor <-->|Localhost UDP| DWM
    DWM --> Main
    DWM --> Pet
    Main <--> UI
    Main <--> Pet
    Pet --> View3D
    Main <--> Mem
    Main <-->|HTTP OpenAI API| LLM
    Main <--> Voice
```

---

## 🚀 Cài đặt & Chạy nhanh

### Yêu cầu
- **Windows 11** (64-bit)
- **Godot Engine 4.7.2** ([Tải tại đây](https://godotengine.org/download/))
- *(Tùy chọn)* **LM Studio** chạy Local Server tại `http://localhost:1234` với model dòng **`qwen3.5-9b`**

### Các bước chạy
1. **Clone kho mã nguồn:**
   ```bash
   git clone https://github.com/zujizoka/lumia-desktop-pet.git
   cd lumia-desktop-pet
   ```
2. **Mở bằng Godot 4.7.2:**
   - Chọn **Import** → chọn file `project.godot`.
   - Đợi Godot tự import `assets/models/lumia_3d.glb` lần đầu (vài giây).
3. **Nhấn `F5` để khởi chạy!**
   - Lumia sẽ xuất hiện ngay trên thanh taskbar với nền trong suốt hoàn toàn.
   - Dù chưa bật LM Studio, Lumia vẫn hoạt động sinh động bằng bộ hành vi cục bộ.

### *(Tùy chọn)* Bật giọng nói tiếng Việt offline (Whisper STT + Piper TTS)
Vì các model âm thanh nặng (`60 – 181 MB`) vượt quá giới hạn lưu trữ Git chuẩn, thư mục `tools/whisper/` và `tools/piper/` được loại khỏi git trong [`.gitignore`](.gitignore). Để dùng micro & giọng đọc tiếng Việt offline:
- Đặt `whisper-cli.exe` và model GGML (ví dụ `ggml-small-q5_1.bin`) vào `tools/whisper/`.
- Đặt `piper.exe` và bộ giọng `vi_VN-vais1000-medium.onnx` (+ `.json`) vào `tools/piper/`.

---

## 🎮 Hướng dẫn sử dụng nhanh

| Thao tác | Kết quả |
| :--- | :--- |
| **Click trái nhanh vào Lumia** | Xoa đầu (`happy`); xoa 3 lần liên tiếp làm bé ngại đỏ mặt (`shy`) |
| **Giữ chuột trái kéo thả** | Nhấc Lumia di chuyển tự do; thả phía trên cửa sổ sẽ đáp thẳng lên mép cửa sổ đó |
| **Click phải vào Lumia** | Mở menu nhanh (**3D/2D**, **`⤢` Thu phóng**, **Tủ đồ**, chat nhanh, **Thoát app**) |
| **Nút `⤢` trên Thanh Chat / Menu** | Bật khung kéo góc hoặc cuộn chuột chỉnh kích thước `50% – 220%` (`Enter` xác nhận · `Esc` hủy) |
| **Lắc chuột nhanh khi bé ôm chuột** | Lumia chóng mặt (`dizzy`) và thả chuột ngay lập tức |
| **Kéo-thả ảnh / thư mục vào Lumia** | Ảnh tự nạp vào `VisionManager` để hỏi AI; thư mục hiển thị ngay nội dung bên trong |
| **Nút `⚙` trên Thanh Chat nổi** | Đổi URL/Model LM Studio, chỉnh `System Prompt`, bật/tắt leo cửa sổ, ôm chuột, icon Desktop, **Đừng làm phiền (DND)** |

### Thêm bộ trang phục 2D mới
Tạo một thư mục mới tại `assets/outfits/<ten_outfit>/` chứa tối thiểu file `idle.png` (`320×320`, nền trong suốt), sau đó bấm **↻** trong **Tủ đồ (`👗`)** — ứng dụng sẽ tự nhận diện ngay lập tức.

---

## 📁 Cấu trúc dự án

```text
lumia-desktop-pet/
├── assets/
│   ├── models/lumia_3d.glb          # Mô hình 3D VRoid Hybrid (3 outfits · 23 animations · 15 SpringBones)
│   └── outfits/{casual,pajama,winter}/  # Sprite 2D tĩnh & ảnh đại diện Tủ đồ
├── scenes/                          # main.tscn, lumia_3d_view.tscn, floating_chat_bar.tscn, ...
├── scripts/
│   ├── main.gd                      # Điều phối cửa sổ, xuyên chuột DWM, kéo-thả tệp & sự kiện
│   ├── pet_behavior.gd              # State machine hành vi, leo cửa sổ, ôm chuột, trọng lực
│   ├── lumia_3d_controller.gd       # Điều khiển 3D 3 lớp (AnimationTree, SpringBone, LookAt, BlendShapes)
│   ├── desktop_world_monitor.gd     # Nhận dữ liệu Win32 DWM/UIA & điều khiển WS_EX_TRANSPARENT
│   ├── resize_overlay.gd            # Khung kéo thu phóng trực tiếp 50%–220% + thanh Xác nhận
│   ├── floating_chat_bar.gd         # Thanh chat nổi, Tủ đồ (👗) và bảng Cài đặt AI (⚙)
│   ├── ai_client.gd                 # Giao tiếp LM Studio OpenAI-compatible API + Vision + Parse tag
│   ├── memory_manager.gd            # Cấu hình JSON & ký ức 3 tầng bền vững có sao lưu tự động
│   ├── vision_manager.gd            # Chụp màn hình & nén ảnh base64 cho multimodal LLM
│   ├── voice_manager.gd             # Whisper STT & Piper TTS tiếng Việt offline
│   └── ...
├── shaders/                         # anime_cel.gdshader & pet_2d_outline.gdshader
├── tests/test_smoke.gd              # Bộ kiểm thử tự động toàn diện (headless Godot 4.7.2)
├── tools/
│   ├── DesktopSensorHelper.cs       # Cảm biến Windows 11 (DWM + UI Automation + WS_EX_TRANSPARENT)
│   ├── ActiveWindowHelper.cs        # Nhận biết ứng dụng đang sử dụng
│   ├── ScreenCaptureHelper.cs       # Chụp màn hình nền tốc độ cao
│   └── vroid_014/                   # Script Blender 5.2 hợp nhất 3 bộ đồ & xuất 23 hoạt ảnh
├── LICENSE                          # Giấy phép MIT
└── project.godot
```

---

## 🧪 Kiểm thử & Biên dịch tiện ích Win32

### Chạy kiểm thử tự động (Headless)
```powershell
godot_console.exe --headless --path "." --script "res://tests/test_smoke.gd"
```

### Tự biên dịch lại `desktop_sensor.exe` (C# .NET Framework tích hợp sẵn trên Windows 11)
```powershell
& "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ `
  /out:"tools\desktop_sensor.exe" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationClient.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationTypes.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\WindowsBase.dll" `
  "tools\DesktopSensorHelper.cs"
```

---

## 📄 Giấy phép (License)

Dự án được phát hành theo giấy phép **[MIT License](LICENSE)** — xem chi tiết tại file [LICENSE](LICENSE).

> **Lưu ý về tài nguyên bên thứ ba:**
> - Mã nguồn GDScript, C#, Shader và kịch bản tự động hóa thuộc giấy phép MIT.
> - Tài sản cơ sở nhân vật được dựng từ **VRoid Studio**; các công cụ AI cục bộ tích hợp tùy chọn (**LM Studio**, **Qwen3.5**, **whisper.cpp**, **Piper TTS**) tuân theo giấy phép riêng của từng dự án tương ứng.
