# Lumia Desktop Pet (Godot 4.7.2 + Local LLM `Qwen3.5-9B`)

Ứng dụng **Desktop Pet 3D/2D** chạy nổi trực tiếp trên màn hình Windows 11 bằng **Godot 4.7.2 (GDScript)**, kết nối cục bộ với **LM Studio** (OpenAI-compatible API, mặc định dòng model `qwen3.5-9b`).

## Tính năng nổi bật

- **Nhân vật Lumia 3D VRoid Hybrid + Chuyển nhanh 3D / 2D tĩnh:**
  - Mô hình 3D thống nhất [lumia_3d.glb](assets/models/lumia_3d.glb) tích hợp sẵn **3 bộ trang phục** (`Outfit_Casual`, `Outfit_Pajama`, `Outfit_Winter`) dùng chung 1 bộ xương Humanoid (đổi đồ tức thì), **23 hoạt ảnh pha trộn mượt** (`AnimationTree`), **15 chuỗi vật lý `SpringBoneSimulator3D`** cho tóc bạc, ahoge, chân váy xếp ly và đuôi khăn đông, `LookAtModifier3D` dõi theo con trỏ chuột, biểu cảm BlendShapes + tự chớp mắt + nhép miệng lip-sync.
  - Chuyển đổi tức thì giữa **3D** và **2D ảnh tĩnh** (`assets/outfits/<outfit>/`) ngay trên thanh điều khiển hoặc trong Cài đặt.
- **Tương tác màn hình Windows 11 tự nhiên (không `SetWindowRgn` gây xé hình):**
  - Xuyên chuột thuần DWM Windows 11 (`WS_EX_LAYERED | WS_EX_TRANSPARENT`) qua cảm biến nền siêu nhẹ [DesktopSensorHelper.cs](tools/DesktopSensorHelper.cs) (`desktop_sensor.exe` — tự tắt sạch theo `parent-pid`).
  - **Leo & ngồi vắt vẻo trên cửa sổ:** Lumia tự nhận biết các cửa sổ đang mở theo thứ tự Z, leo lên ngồi đung đưa chân trên thanh tiêu đề, trượt theo khi bạn kéo cửa sổ, và giật mình rơi nhẹ xuống taskbar nếu bạn đóng cửa sổ.
  - **Ôm con trỏ chuột an toàn:** Bám dính mượt 60 FPS theo con trỏ chuột, vẫn cho click xuyên 100% xuống ứng dụng phía dưới, **không bao giờ tự di chuyển chuột của bạn**; lắc nhanh chuột qua lại để Lumia chóng mặt nhả tay ngay.
  - **Icon Desktop & Kéo-thả tệp trực tiếp:** Quét icon ngoài màn hình nền qua Microsoft UI Automation (không đọc bộ nhớ tiến trình khác); kéo-thả ảnh/thư mục/tệp thẳng vào người Lumia để bé xem ảnh hoặc đọc nội dung thư mục.
  - Tự động tạm dừng khi mở game/video toàn màn hình, kèm công tắc **Đừng làm phiền (DND)** trong `⚙ Settings`.
- **Thu phóng kích thước trực tiếp (`⤢`):**
  - Bấm **`⤢`** trên Thanh Chat nổi hoặc menu chuột phải để mở khung kéo 4 góc / cuộn chuột (`50% – 220%`), bấm **`✓ Xác nhận`** để lưu bền vững vào `character_config.json`.
- **Thanh Chat nổi độc lập (`FloatingChatBar`), Tủ đồ (`👗`) & Ký ức bền vững:**
  - Kéo thả tự do, tự thu gọn thành nút tròn `52×52 px` sau 25 giây không tương tác.
  - Tủ đồ tự động quét `res://assets/outfits/`, cài đặt AI trực tiếp không cần khởi động lại app.
  - Ký ức 3 tầng (`pinned_memory` + `core_memory` + lịch sử chat gần nhất + bản sao lưu chống mất dữ liệu tại `user://memory.backup.json`).
  - Hỗ trợ xem ảnh/chụp màn hình (`VisionManager`) và trò chuyện giọng nói tiếng Việt offline (`VoiceManager`: Whisper STT + Piper TTS).

## Cách chạy dự án

1. Mở **Godot Engine 4.7.2** → chọn **Import** → chọn `project.godot`.
2. Đợi Godot import xong `assets/models/lumia_3d.glb` rồi nhấn **F5** để chạy.
3. *(Tùy chọn)* Mở **LM Studio**, load model `qwen3.5-9b` và bật **Local Server** ở `http://localhost:1234` (nếu tắt LM Studio, Lumia vẫn tự hoạt động bằng State Machine cục bộ).
4. *(Tùy chọn giọng nói offline)* Đặt `whisper-cli.exe` + model GGML vào `tools/whisper/` và `piper.exe` + giọng `vi_VN-vais1000-medium.onnx` vào `tools/piper/` (các file model nặng > 60–180 MB được loại khỏi git qua `.gitignore`).

## Kiểm thử tự động

Chạy toàn bộ bộ kiểm thử headless bằng Godot 4.7.2:

```powershell
godot_console.exe --headless --path "." --script "res://tests/test_smoke.gd"
```

## Biên dịch lại các tiện ích Win32 C# (nếu cần)

```powershell
& "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ `
  /out:"tools\desktop_sensor.exe" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationClient.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationTypes.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\WindowsBase.dll" `
  "tools\DesktopSensorHelper.cs"
```
