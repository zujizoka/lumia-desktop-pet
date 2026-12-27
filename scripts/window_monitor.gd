class_name WindowMonitor
extends Node

## Theo dõi cửa sổ ứng dụng đang mở trên Windows 11 theo thời gian thực ở luồng nền:
## - Gọi helper siêu nhẹ `tools/active_window.exe` (~20ms, không chặn main thread, không giật animation).
## - Tự bỏ qua chính cửa sổ LumiaPet để khi người dùng bấm vào Thanh Chat nổi,
##   Lumia vẫn nhớ chính xác ứng dụng cậu vừa dùng trước đó (VS Code, YouTube, Game, Godot...).
## - Phân loại nhóm ứng dụng + đo thời gian sử dụng liên tục để cấp ngữ cảnh tự nhiên cho AI.

signal active_app_changed(app_info: Dictionary)

const POLL_INTERVAL_SEC := 8.0
const MAX_TITLE_LEN := 60

const IGNORED_PROCESSES: PackedStringArray = [
	"shellexperiencehost",
	"searchhost",
	"startmenuexperiencehost",
	"lockapp",
	"taskmgr",
	"snippingtool",
	"screenclippinghost",
	"textinputhost",
	"dwm",
	"idle",
]

var enabled: bool = true
var _is_headless: bool = false
var _timer: Timer
var _worker_thread: Thread
var _worker_running: bool = false
var _helper_exe_path: String = ""

var current_process: String = ""
var current_app_name: String = ""
var current_category: String = ""
var current_title: String = ""
var _app_started_unix: float = 0.0
var _last_seen_unix: float = 0.0


static func _resolve_tool_path(rel_subpath: String) -> String:
	var external := OS.get_executable_path().get_base_dir().path_join(rel_subpath)
	if FileAccess.file_exists(external):
		return external
	return ProjectSettings.globalize_path("res://" + rel_subpath)


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_helper_exe_path = _resolve_tool_path("tools/active_window.exe")

	_timer = Timer.new()
	_timer.wait_time = POLL_INTERVAL_SEC
	_timer.one_shot = false
	_timer.timeout.connect(_on_poll_timeout)
	add_child(_timer)

	if not _is_headless and OS.get_name() == "Windows":
		_timer.start()
		call_deferred("_on_poll_timeout")


func _exit_tree() -> void:
	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()


func set_enabled(is_enabled: bool) -> void:
	enabled = is_enabled
	if not enabled:
		current_process = ""
		current_app_name = ""
		current_category = ""
		current_title = ""
		_app_started_unix = 0.0


func _on_poll_timeout() -> void:
	if not enabled or _is_headless or OS.get_name() != "Windows":
		return
	if _worker_running:
		return
	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()
	_worker_running = true
	_worker_thread = Thread.new()
	_worker_thread.start(_poll_worker)


func _poll_worker() -> void:
	var result := _query_windows_foreground()
	call_deferred("_on_poll_finished", result)


func _query_windows_foreground() -> Dictionary:
	var output: Array = []
	var exit_code := -1
	if _helper_exe_path != "" and FileAccess.file_exists(_helper_exe_path):
		exit_code = OS.execute(_helper_exe_path, PackedStringArray(), output, true)
	else:
		# Fallback PowerShell nếu không có active_window.exe
		var ps_cmd := (
			"$sig='[DllImport(\"user32.dll\")] public static extern IntPtr GetForegroundWindow();"
			+ "[DllImport(\"user32.dll\",CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h,System.Text.StringBuilder s,int n);"
			+ "[DllImport(\"user32.dll\")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);';"
			+ "$t=Add-Type -MemberDefinition $sig -Name WFG -Namespace L -PassThru;"
			+ "$h=$t::GetForegroundWindow();$sb=New-Object System.Text.StringBuilder 256;[void]$t::GetWindowText($h,$sb,256);"
			+ "$p=[uint32]0;[void]$t::GetWindowThreadProcessId($h,[ref]$p);"
			+ "$pn=(Get-Process -Id $p -ErrorAction SilentlyContinue).ProcessName;"
			+ "@{process=$pn;title=$sb.ToString()} | ConvertTo-Json -Compress"
		)
		exit_code = OS.execute("powershell.exe", PackedStringArray(["-NoProfile", "-WindowStyle", "Hidden", "-Command", ps_cmd]), output, true)

	if exit_code != 0 or output.is_empty():
		return {}
	var raw := String(output[0]).strip_edges()
	var j := JSON.new()
	if j.parse(raw) == OK and j.data is Dictionary:
		return j.data
	return {}


func _on_poll_finished(raw_info: Dictionary) -> void:
	_worker_running = false
	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()
	if not enabled or raw_info.is_empty():
		return

	var proc := String(raw_info.get("process", "")).strip_edges()
	var title := String(raw_info.get("title", "")).strip_edges()
	apply_observed_window(proc, title)


## Cập nhật trạng thái ứng dụng đang mở (tách hàm public để test headless dễ dàng)
func apply_observed_window(proc_name: String, window_title: String, now_unix: float = -1.0) -> void:
	if not enabled:
		return
	var info := classify_window(proc_name, window_title)
	if info.is_empty() or bool(info.get("ignored", false)):
		return

	var ts := now_unix if now_unix > 0.0 else Time.get_unix_time_from_system()
	var new_app := String(info.get("app_name", ""))
	var new_cat := String(info.get("category", "other"))
	var new_title := String(info.get("title", ""))

	var changed := (new_app != current_app_name or new_cat != current_category)
	if changed or _app_started_unix <= 0.0:
		_app_started_unix = ts
	current_process = String(info.get("process", ""))
	current_app_name = new_app
	current_category = new_cat
	current_title = new_title
	_last_seen_unix = ts

	if changed:
		active_app_changed.emit(get_context_snapshot(ts))


## Ảnh chụp ngữ cảnh ứng dụng hiện tại để truyền vào AIClient
func get_context_snapshot(now_unix: float = -1.0) -> Dictionary:
	if not enabled or current_app_name == "":
		return {}
	var ts := now_unix if now_unix > 0.0 else Time.get_unix_time_from_system()
	var dur_sec := maxf(0.0, ts - _app_started_unix) if _app_started_unix > 0.0 else 0.0
	return {
		"process": current_process,
		"app_name": current_app_name,
		"category": current_category,
		"title": current_title,
		"duration_sec": dur_sec,
		"duration_text": format_duration_vi(dur_sec),
	}


## Định dạng 1 dòng gọn gàng, thân thiện cho system prompt / autonomous prompt
func format_context_line(now_unix: float = -1.0) -> String:
	var snap := get_context_snapshot(now_unix)
	if snap.is_empty():
		return ""
	var app_name := String(snap["app_name"])
	var cat := String(snap["category"])
	var title := String(snap["title"])
	var dur := String(snap["duration_text"])
	if title != "" and title.to_lower() != app_name.to_lower():
		return "%s — \"%s\" (nhóm: %s, đang mở khoảng %s)" % [app_name, title, cat, dur]
	return "%s (nhóm: %s, đang mở khoảng %s)" % [app_name, cat, dur]


## Phân loại cửa sổ Windows 11 sạch & an toàn quyền riêng tư (static để test headless)
static func classify_window(proc_name: String, window_title: String) -> Dictionary:
	var p := proc_name.strip_edges().to_lower()
	var t := window_title.strip_edges()
	var tl := t.to_lower()

	if p == "" and t == "":
		return { "ignored": true }

	# Bỏ qua chính Lumia Desktop Pet và cửa sổ hệ thống Windows
	if IGNORED_PROCESSES.has(p):
		return { "ignored": true }
	if p == "lumiadesktoppet" or tl.contains("lumia desktop pet") or (p.contains("godot") and tl == "lumia desktop pet"):
		return { "ignored": true }
	if p == "explorer" and (t == "" or tl == "program manager" or tl == "task switching"):
		return { "ignored": true }

	var clean_title := sanitize_title(t)
	var app_name := proc_name.strip_edges()
	var category := "other"

	# 1. Trình duyệt Web (phân nhánh theo nội dung tiêu đề tab)
	if p in ["chrome", "msedge", "firefox", "brave", "opera", "vivaldi", "arc", "coccoc"]:
		var browser_label := _friendly_browser_name(p)
		if _contains_any(tl, ["youtube", "netflix", "twitch", "tiktok", "bilibili", "anime", "phim", "iqiyi"]):
			category = "browser_video"
			app_name = "YouTube / Video (%s)" % browser_label if tl.contains("youtube") else "Xem video (%s)" % browser_label
		elif _contains_any(tl, ["facebook", "messenger", "reddit", "instagram", "threads", "x.com", "twitter", "discord"]):
			category = "browser_social"
			app_name = "Mạng xã hội (%s)" % browser_label
		elif _contains_any(tl, ["github", "gitlab", "stack overflow", "colab", "hugging face", "docs", "notion", "figma", "localhost", "127.0.0.1", "gmail", "drive", "chatgpt", "gemini", "claude", "unsloth"]):
			category = "browser_work"
			app_name = "Làm việc / Học trên %s" % browser_label
		else:
			category = "browser"
			app_name = browser_label

	# 2. Lập trình / Dev / Terminal
	elif p in ["code", "cursor", "windsurf", "antigravity", "devenv", "pycharm64", "idea64", "webstorm64", "rider64", "sublime_text", "notepad++", "windowsterminal", "wt", "powershell", "pwsh", "cmd"] or p.contains("godot"):
		category = "coding"
		if p == "code":
			app_name = "VS Code"
		elif p.contains("godot"):
			app_name = "Godot Engine"
		elif p == "cursor":
			app_name = "Cursor"
		elif p == "antigravity":
			app_name = "Antigravity IDE"
		elif p in ["windowsterminal", "wt", "powershell", "pwsh", "cmd"]:
			app_name = "Terminal"

	# 3. Game & Giả lập
	elif p in ["steam", "steamwebhelper", "leagueclient", "leagueclientux", "league of legends", "valorant-win64-shipping", "genshinimpact", "starrail", "client-win64-shipping", "minecraft", "javaw", "eldenring", "cs2", "dota2", "robloxplayerbeta", "epicgameslauncher", "mumuplayer", "hd-player"] or _contains_any(tl, ["league of legends", "valorant", "genshin", "honkai", "wuthering", "steam", "minecraft", "elden ring"]):
		category = "gaming"
		app_name = _friendly_game_name(p, t)

	# 4. Học tập & Văn phòng
	elif p in ["winword", "excel", "powerpnt", "obsidian", "notion", "anki", "acrobat", "foxitpdfreader", "zotero", "onenote", "notepad"]:
		category = "study_office"
		match p:
			"winword": app_name = "Microsoft Word"
			"excel": app_name = "Microsoft Excel"
			"powerpnt": app_name = "PowerPoint"
			"obsidian": app_name = "Obsidian"
			"notion": app_name = "Notion"
			"anki": app_name = "Anki"

	# 5. Nhắn tin & Âm nhạc
	elif p in ["discord", "zalo", "telegram", "spotify", "musicbee", "foobar2000", "vlc", "potplayermini64"]:
		category = "chat_music"
		if p == "spotify":
			app_name = "Spotify"
		elif p == "discord":
			app_name = "Discord"
		elif p == "zalo":
			app_name = "Zalo"
		elif p == "telegram":
			app_name = "Telegram"

	# 6. AI Local
	elif p.contains("lm studio") or tl.contains("lm studio") or tl.contains("sillytavern"):
		category = "ai_local"
		app_name = "LM Studio" if tl.contains("lm studio") or p.contains("lm studio") else "SillyTavern"

	# 7. Đồ họa / Dựng phim
	elif p in ["photoshop", "illustrator", "blender", "aseprite", "krita", "clipstudiopaint", "premiere", "davinci resolve", "capcut"]:
		category = "creative"

	return {
		"ignored": false,
		"process": p,
		"app_name": app_name,
		"category": category,
		"title": clean_title,
	}


static func sanitize_title(raw_title: String) -> String:
	var s := raw_title.strip_edges()
	# Loại bỏ hậu tố tên trình duyệt rườm rà cho gọn token
	for suffix in [" - Google Chrome", " - Microsoft​ Edge", " - Microsoft Edge", " — Mozilla Firefox", " - Brave", " - Visual Studio Code"]:
		if s.ends_with(suffix):
			s = s.substr(0, s.length() - suffix.length()).strip_edges()
	# Ẩn email/token dài nếu lỡ xuất hiện trong tiêu đề cửa sổ
	var email_re := RegEx.new()
	if email_re.compile("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}") == OK:
		s = email_re.sub(s, "[email]", true)
	if s.length() > MAX_TITLE_LEN:
		s = s.substr(0, MAX_TITLE_LEN - 1).strip_edges() + "…"
	return s


static func format_duration_vi(sec: float) -> String:
	if sec < 60.0:
		return "vài giây"
	var mins := int(sec / 60.0)
	if mins < 60:
		return "%d phút" % mins
	var hrs := int(mins / 60.0)
	var rem := mins % 60
	if rem == 0:
		return "%d tiếng" % hrs
	return "%d tiếng %d phút" % [hrs, rem]


static func _contains_any(haystack: String, needles: Array[String]) -> bool:
	for n in needles:
		if haystack.contains(n):
			return true
	return false


static func _friendly_browser_name(p: String) -> String:
	match p:
		"chrome": return "Chrome"
		"msedge": return "Edge"
		"firefox": return "Firefox"
		"brave": return "Brave"
		"opera": return "Opera"
		"coccoc": return "Cốc Cốc"
		_: return "Trình duyệt"


static func _friendly_game_name(p: String, title: String) -> String:
	if p.contains("league") or title.to_lower().contains("league"):
		return "Liên Minh Huyền Thoại"
	if p.contains("valorant") or title.to_lower().contains("valorant"):
		return "Valorant"
	if p.contains("genshin") or title.to_lower().contains("genshin"):
		return "Genshin Impact"
	if p.contains("starrail") or title.to_lower().contains("honkai"):
		return "Honkai: Star Rail"
	if p.contains("steam"):
		return "Steam"
	if p.contains("mumuplayer"):
		return "Game (MuMuPlayer)"
	return "Chơi game"
