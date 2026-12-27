<div align="center">

<img src="icon.png" alt="Lumia Desktop Pet Icon" width="112"/>

# ✨ Lumia Desktop Pet

**Godot 4.7.2 & ローカルLLM（LM Studio · Qwen3.5-9B）で動く Windows 11 向け 3D/2D アニメデスクトップマスコット**

[🇻🇳 Tiếng Việt](README.md) &nbsp;|&nbsp; [🇬🇧 English](README.en.md) &nbsp;|&nbsp; 🇯🇵 **日本語**

<br/>

[![Download v0.1](https://img.shields.io/badge/Download-v0.1%20Windows%2011-EC4899?style=for-the-badge&logo=github&logoColor=white)](https://github.com/zujizoka/lumia-desktop-pet/releases/latest)
[![Godot Engine](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Platform](https://img.shields.io/badge/Platform-Windows%2011-0078D6?style=for-the-badge&logo=windows11&logoColor=white)](#)
[![Local AI](https://img.shields.io/badge/Local%20AI-LM%20Studio%20%7C%20Qwen3.5--9B-8A2BE2?style=for-the-badge)](#)
[![Languages](https://img.shields.io/badge/Code-GDScript%20%2B%20C%23%20Win32-2E8B57?style=for-the-badge)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-F59E0B?style=for-the-badge)](LICENSE)

<br/>

<img src="docs/images/outfits_showcase.png" alt="Lumia 3D衣装・表情ショーケース" width="92%"/>

*1つのHumanoidボーンを共有する3種類の3D衣装（`Casual`・`Pajama`・`Winter`）と、Godot 4.7.2上のリアルタイム髪・スカート・マフラー物理演算。*

</div>

---

## 🌟 主な機能

| カテゴリ | 内容 |
| :--- | :--- |
| **🎨 VRoidハイブリッド 3D ＋ 2D静止画切替** | 単一モデル [`lumia_3d.glb`](assets/models/lumia_3d.glb) に **3種類の着せ替え衣装**、**23種類の滑らかなアニメーション**（`AnimationTree`）、**15系統の `SpringBoneSimulator3D` 物理演算**（白銀ボブ髪・アホ毛・プリーツスカート・冬マフラー）、マウス追従の `LookAtModifier3D`、表情ブレンドシェイプ・自動まばたき・リップシンクを統合。ワンクリックで **3D / 2D静止画モード** を切替可能。 |
| **🪟 ちらつき・欠けゼロの Windows 11 ウィンドウ連携** | 従来の GDI `SetWindowRgn` ではなく純粋な DWM クリック透過（`WS_EX_LAYERED \| WS_EX_TRANSPARENT`）を採用し、**60 FPS での欠け・残像・ティアリングを完全に解消**。Zオーダー順に開いているウィンドウを認識してタイトルバーへよじ登り、足をぶらぶらさせて座ったり、ウィンドウ移動に合わせて追従したり、閉じたときに驚いてタスクバーへ着地します。 |
| **🖱️ 安全なカーソル抱きつき ＆ ドラッグ＆ドロップ** | マウスカーソルを追いかけて `12〜18秒` ほど寄り添って抱きつきます。**クリックは100%背面のアプリへ透過し、ユーザーのマウスを勝手に動かすことは一切ありません**。マウスを素早く左右に振ると目を回してすぐ離れます。画像やフォルダをルミアへ直接ドラッグ＆ドロップして反応させることも可能です。 |
| **⤢ 画面上で直接サイズ変更（`50% – 220%`）** | **`⤢`** ボタンから四隅ハンドル／マウスホイールでリアルタイムに拡大・縮小でき、**`✓ 確定`** で設定を永続保存します。 |
| **🧠 自律型ローカルAI ＆ 3層永続メモリ** | **LM Studio**（`/v1/chat/completions`・デフォルト `qwen3.5-9b`）と連携し、時間帯や使用中アプリに応じて行動・感情・衣装（`[action] [emotion] [outfit]`）を自律決定。LM Studio停止時もローカルのステートマシンで自然に動作します。自動バックアップ付きの3層メモリ（`pinned_memory`・`core_memory`・会話履歴）を搭載。 |
| **💬 フローティングチャット・クローゼット・Vision/音声** | 自由にドラッグ可能で25秒無操作で自動格納される独立チャットバー、**クローゼット（`👗`）**、**AI設定（`⚙`）**、画面キャプチャ／画像認識（`VisionManager`）、オフライン音声入出力（`Whisper STT` ＋ `Piper TTS`）に対応。 |

---

## 🖼️ デスクトップ連携プレビュー

<div align="center">

<img src="docs/images/desktop_interactions.png" alt="カーソル抱きつき＆ライブサイズ変更オーバーレイ" width="92%"/>

*左：148%表示でのカーソル抱きつき（DWMクリック透過により欠け・残像ゼロ） · 右：`⤢` ライブサイズ変更オーバーレイと確定バー。*

<br/>

<img src="docs/images/animations_preview.png" alt="3Dデスクトップ連携アニメーション" width="92%"/>

*デスクトップ連携専用の3Dアニメーション：ウィンドウ登り（`climb`）、縁座り（`ledge_sit`）、カーソル抱きつき（`hug_cursor`）。*

</div>

---

## 🏗️ システム構成

```mermaid
flowchart LR
    subgraph W11["Windows 11 デスクトップ"]
        Sensor["desktop_sensor.exe<br/>(Win32 DWM + Microsoft UIA)"]
        Apps["各アプリウィンドウ / デスクトップアイコン /<br/>カーソル / ファイルD&D"]
    end

    subgraph Godot["Lumia Desktop Pet (Godot 4.7.2)"]
        DWM["DesktopWorldMonitor<br/>(60 FPS カーソル + UDP)"]
        Main["LumiaMain<br/>(WS_EX_TRANSPARENT + UI)"]
        Pet["PetBehavior<br/>(ステートマシン + 物理)"]
        View3D["Lumia3DController (3D)<br/>& PetAnimator (2D)"]
        Mem["MemoryManager<br/>(3層JSON + 自動バックアップ)"]
        UI["FloatingChatBar · クローゼット<br/>ResizeOverlay · SpeechBubble"]
    end

    subgraph LocalAI["ローカルAI (オフライン動作)"]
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
    Main <-->|OpenAI互換 HTTP| LLM
    Main <--> Voice
```

---

## 🚀 クイックスタート

### 動作環境
- **Windows 11**（64-bit）
- **Godot Engine 4.7.2**（[公式サイト](https://godotengine.org/download/)）
- *（任意）* **LM Studio**（`http://localhost:1234` でローカルサーバー起動、推奨モデル **`qwen3.5-9b`**）

### 起動手順
1. **リポジトリをクローン:**
   ```bash
   git clone https://github.com/zujizoka/lumia-desktop-pet.git
   cd lumia-desktop-pet
   ```
2. **Godot 4.7.2 でプロジェクトを開く:**
   - **インポート** → `project.godot` を選択。
   - 初回のみ `assets/models/lumia_3d.glb` の自動インポートが完了するまで数秒待ちます。
3. **`F5` キーで実行！**
   - 枠なし・完全透過・最前面のルミアがタスクバー上に登場します。
   - LM Studio を起動していなくても、ローカルの自律行動で動き回ります。

### *（任意）* オフライン音声機能（Whisper STT / Piper TTS）
大容量の音声モデル（`60〜181 MB`）は [`.gitignore`](.gitignore) によりリポジトリから除外しています。使用する場合は以下へ配置してください：
- `tools/whisper/` に `whisper-cli.exe` と GGML モデル（例：`ggml-small-q5_1.bin`）
- `tools/piper/` に `piper.exe` と ONNX 音声モデル（＋ `.json`）

---

## 🎮 基本操作

| 操作 | 動作 |
| :--- | :--- |
| **ルミアを左クリック** | 頭なで（`happy`）。3回連続でなでると照れ顔コンボ（`shy`）が発動 |
| **左ドラッグ** | 画面上の好きな場所へ移動。開いているウィンドウの上で離すとタイトルバーに着地 |
| **ルミアを右クリック** | クイックメニューを表示（**3D/2D切替**・**`⤢` サイズ変更**・**クローゼット**・チャット・**終了**） |
| **`⤢` ボタン（チャットバー／メニュー）** | 四隅ドラッグやホイールで `50% – 220%` に拡大縮小（`Enter` 確定 · `Esc` キャンセル） |
| **抱きつき中にマウスを素早く振る** | ルミアが目を回して（`dizzy`）すぐにカーソルから離れます |
| **画像・フォルダをルミアへD&D** | 画像は `VisionManager` へ自動添付されAIへ質問可能、フォルダは中身を読み上げます |
| **`⚙` 設定ボタン** | LM Studio の URL/モデル、システムプロンプト、ウィンドウ登り・カーソル抱きつき・アイコン連携・**おやすみモード（DND）** を設定 |

### カスタム 2D 衣装の追加
`assets/outfits/<衣装名>/` フォルダを作成し、透過 PNG の `idle.png`（`320×320`）を配置して **クローゼット（`👗`）** の **↻** を押すだけで自動認識されます。

---

## 📁 プロジェクト構成

```text
lumia-desktop-pet/
├── assets/
│   ├── models/lumia_3d.glb          # 統合VRoidハイブリッド3Dモデル（3衣装・23動作・15 SpringBone）
│   └── outfits/{casual,pajama,winter}/  # 2D静止画スプライト＆クローゼット用サムネイル
├── scenes/                          # main.tscn, lumia_3d_view.tscn, floating_chat_bar.tscn 等
├── scripts/
│   ├── main.gd                      # 透過ウィンドウ・DWMクリック透過・D&D・全体制御
│   ├── pet_behavior.gd              # 自律ステートマシン・ウィンドウ登り・カーソル抱きつき・重力
│   ├── lumia_3d_controller.gd       # 3層3D制御（AnimationTree / SpringBone / LookAt / BlendShapes）
│   ├── desktop_world_monitor.gd     # Win32 DWM/UIA 監視＆WS_EX_TRANSPARENT 制御
│   ├── resize_overlay.gd            # 50%–220% リアルタイムドラッグ縮小拡大UI
│   ├── floating_chat_bar.gd         # 独立チャットバー・クローゼット（👗）・AI設定（⚙）
│   ├── ai_client.gd                 # LM Studio OpenAI互換クライアント・Vision・タグ解析
│   ├── memory_manager.gd            # JSON設定＆自動バックアップ付き3層メモリ管理
│   ├── vision_manager.gd            # 画面キャプチャ＆マルチモーダルLLM向けJPEG Base64圧縮
│   ├── voice_manager.gd             # オフライン Whisper STT / Piper TTS パイプライン
│   └── ...
├── shaders/                         # anime_cel.gdshader & pet_2d_outline.gdshader
├── tests/test_smoke.gd              # ヘッドレス自動スモークテスト一式（Godot 4.7.2）
├── tools/
│   ├── DesktopSensorHelper.cs       # Windows 11 ネイティブセンサー（DWM + UIA + WS_EX_TRANSPARENT）
│   ├── ActiveWindowHelper.cs        # アクティブウィンドウ検出ヘルパー
│   ├── ScreenCaptureHelper.cs       # 高速スクリーンショット取得ヘルパー
│   └── vroid_014/                   # Blender 5.2 ハイブリッド統合・23動作エクスポートスクリプト
├── LICENSE                          # MIT ライセンス
└── project.godot
```

---

## 🧪 自動テスト・ネイティブヘルパーのビルド

### ヘッドレス自動テストの実行
```powershell
godot_console.exe --headless --path "." --script "res://tests/test_smoke.gd"
```

### `desktop_sensor.exe` の再ビルド（Windows 11 標準の .NET Framework `csc.exe` を使用）
```powershell
& "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ `
  /out:"tools\desktop_sensor.exe" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationClient.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\UIAutomationTypes.dll" `
  /r:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF\WindowsBase.dll" `
  "tools\DesktopSensorHelper.cs"
```

---

## 📄 ライセンス

本プロジェクトは **[MIT License](LICENSE)** のもとで公開されています。詳細は [LICENSE](LICENSE) をご覧ください。

> **サードパーティに関する表記:**
> - 本リポジトリ内の GDScript・C#・シェーダー・自動化スクリプトは MIT ライセンスが適用されます。
> - キャラクターのベースアセットには **VRoid Studio** を使用しています。また任意連携のローカルAIツール（**LM Studio**・**Qwen3.5**・**whisper.cpp**・**Piper TTS**）は各プロジェクトのライセンスに従います。
