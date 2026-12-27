using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows;
using System.Windows.Automation;

namespace LumiaTools
{
    /// <summary>
    /// Native Windows 11 Desktop Sensor Daemon for Lumia Desktop Pet:
    /// - Streams Z-ordered visible app window bounds (exact DWM extended frame), global cursor state,
    ///   fullscreen game/video detection, and Microsoft UI Automation (UIA) Desktop Icons over localhost UDP.
    /// - 100% sanctioned Microsoft Win32 + UIAutomation APIs (zero cross-process memory reading).
    /// - Auto-exits immediately if parent Godot PID exits (zero zombie processes).
    /// </summary>
    internal static class DesktopSensorHelper
    {
        private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [StructLayout(LayoutKind.Sequential)]
        private struct RECT
        {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct POINT
        {
            public int X;
            public int Y;
        }

        private const int DWMWA_EXTENDED_FRAME_BOUNDS = 9;
        private const int DWMWA_CLOAKED = 14;
        private const int GWL_EXSTYLE = -20;
        private const int WS_EX_TRANSPARENT = 0x00000020;
        private const int WS_EX_TOOLWINDOW = 0x00000080;
        private const int WS_EX_LAYERED = 0x00080000;
        private const int WS_EX_NOACTIVATE = 0x08000000;
        private const uint LWA_ALPHA = 0x00000002;
        private const int SM_XVIRTUALSCREEN = 76;
        private const int SM_YVIRTUALSCREEN = 77;
        private const int SM_CXSCREEN = 0;
        private const int SM_CYSCREEN = 1;

        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        [DllImport("user32.dll")]
        private static extern bool SetProcessDpiAwarenessContext(IntPtr dpiContext);

        [DllImport("user32.dll")]
        private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll")]
        private static extern bool IsIconic(IntPtr hWnd);

        [DllImport("user32.dll")]
        private static extern bool IsZoomed(IntPtr hWnd);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

        [DllImport("user32.dll")]
        private static extern int GetWindowTextLength(IntPtr hWnd);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

        [DllImport("user32.dll")]
        private static extern int GetWindowLong(IntPtr hWnd, int nIndex);

        [DllImport("user32.dll")]
        private static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

        [DllImport("user32.dll")]
        private static extern bool SetLayeredWindowAttributes(IntPtr hWnd, uint crKey, byte bAlpha, uint dwFlags);

        [DllImport("user32.dll")]
        private static extern int SetWindowRgn(IntPtr hWnd, IntPtr hRgn, bool bRedraw);

        [DllImport("user32.dll")]
        private static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        [DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        private static extern bool GetCursorPos(out POINT lpPoint);

        [DllImport("user32.dll")]
        private static extern short GetAsyncKeyState(int vKey);

        [DllImport("user32.dll")]
        private static extern int GetSystemMetrics(int nIndex);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr FindWindowEx(IntPtr hwndParent, IntPtr hwndChildAfter, string lpszClass, string lpszWindow);

        [DllImport("dwmapi.dll")]
        private static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out RECT pvAttribute, int cbAttribute);

        [DllImport("dwmapi.dll")]
        private static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out int pvAttribute, int cbAttribute);

        private static readonly HashSet<string> IgnoredProcs = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "shellexperiencehost", "searchhost", "startmenuexperiencehost",
            "lockapp", "textinputhost", "dwm", "idle", "systemsettings",
            "nvidia overlay", "gamebar", "widgets", "widgetservice",
            "desktop_sensor", "active_window", "screen_capture",
        };

        private static readonly Dictionary<uint, string> ProcNameCache = new Dictionary<uint, string>();
        private static long _lastCacheClearTick = 0;

        private static volatile string _cachedIconsJson = "[]";
        private static volatile bool _running = true;
        private static volatile bool _lastFullscreenBusy = false;
        private static volatile bool _lastUserInputActive = false;
        private static IntPtr _layeredHwnd = IntPtr.Zero;
        private static readonly object _styleLock = new object();

        private static void ApplyWindowClickThrough(IntPtr targetHwnd, bool clickThrough)
        {
            if (targetHwnd == IntPtr.Zero) return;
            lock (_styleLock)
            {
                int ex = GetWindowLong(targetHwnd, GWL_EXSTYLE);
                bool needLayerInit = (_layeredHwnd != targetHwnd) || ((ex & WS_EX_LAYERED) == 0);
                int nextEx = ex | WS_EX_LAYERED;
                if (clickThrough) nextEx |= WS_EX_TRANSPARENT;
                else nextEx &= ~WS_EX_TRANSPARENT;
                if (nextEx != ex)
                {
                    SetWindowLong(targetHwnd, GWL_EXSTYLE, nextEx);
                }
                if (needLayerInit)
                {
                    SetWindowRgn(targetHwnd, IntPtr.Zero, true);
                    SetLayeredWindowAttributes(targetHwnd, 0, 255, LWA_ALPHA);
                    _layeredHwnd = targetHwnd;
                }
            }
        }

        private static string EscapeJson(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            var sb = new StringBuilder(s.Length + 8);
            foreach (char c in s)
            {
                switch (c)
                {
                    case '\\': sb.Append("\\\\"); break;
                    case '"': sb.Append("\\\""); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 0x20) sb.Append("\\u" + ((int)c).ToString("x4"));
                        else sb.Append(c);
                        break;
                }
            }
            return sb.ToString();
        }

        private static string GetProcessNameCached(uint pid)
        {
            if (pid == 0) return "";
            long now = Environment.TickCount;
            if (Math.Abs(now - _lastCacheClearTick) > 30000)
            {
                ProcNameCache.Clear();
                _lastCacheClearTick = now;
            }
            string name;
            if (ProcNameCache.TryGetValue(pid, out name)) return name;
            try
            {
                using (var p = Process.GetProcessById((int)pid))
                {
                    name = p.ProcessName ?? "";
                }
            }
            catch
            {
                name = "";
            }
            ProcNameCache[pid] = name;
            return name;
        }

        private static IntPtr FindDesktopListView()
        {
            IntPtr progman = FindWindow("Progman", null);
            IntPtr defView = IntPtr.Zero;
            if (progman != IntPtr.Zero)
            {
                defView = FindWindowEx(progman, IntPtr.Zero, "SHELLDLL_DefView", null);
            }
            if (defView == IntPtr.Zero)
            {
                IntPtr worker = IntPtr.Zero;
                for (int i = 0; i < 64; i++)
                {
                    worker = FindWindowEx(IntPtr.Zero, worker, "WorkerW", null);
                    if (worker == IntPtr.Zero) break;
                    defView = FindWindowEx(worker, IntPtr.Zero, "SHELLDLL_DefView", null);
                    if (defView != IntPtr.Zero) break;
                }
            }
            if (defView == IntPtr.Zero) return IntPtr.Zero;
            return FindWindowEx(defView, IntPtr.Zero, "SysListView32", "FolderView");
        }

        private static string ScanDesktopIconsViaUIA()
        {
            try
            {
                IntPtr lv = FindDesktopListView();
                if (lv == IntPtr.Zero) return "[]";
                AutomationElement root = AutomationElement.FromHandle(lv);
                if (root == null) return "[]";

                var cond = new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.ListItem);
                AutomationElementCollection items = root.FindAll(TreeScope.Children, cond);
                if (items == null || items.Count == 0) return "[]";

                var sb = new StringBuilder(1024);
                sb.Append('[');
                int added = 0;
                int limit = Math.Min(items.Count, 40);
                for (int i = 0; i < limit; i++)
                {
                    try
                    {
                        AutomationElement el = items[i];
                        Rect r = el.Current.BoundingRectangle;
                        if (r.IsEmpty || double.IsInfinity(r.X) || double.IsNaN(r.X) || r.Width < 16 || r.Height < 16)
                            continue;
                        string name = el.Current.Name ?? "";
                        if (name.Length > 48) name = name.Substring(0, 48);
                        if (added > 0) sb.Append(',');
                        sb.Append("{\"n\":\"").Append(EscapeJson(name))
                          .Append("\",\"x\":").Append((int)Math.Round(r.X))
                          .Append(",\"y\":").Append((int)Math.Round(r.Y))
                          .Append(",\"w\":").Append((int)Math.Round(r.Width))
                          .Append(",\"h\":").Append((int)Math.Round(r.Height))
                          .Append('}');
                        added++;
                    }
                    catch
                    {
                        // Skip transient icon element
                    }
                }
                sb.Append(']');
                return sb.ToString();
            }
            catch
            {
                return "[]";
            }
        }

        private static bool IsAnyCommonKeyDown()
        {
            // Check Ctrl, Shift, Alt, Space, Enter, Esc, Tab, and WASD
            int[] keys = { 0x09, 0x0D, 0x10, 0x11, 0x12, 0x1B, 0x20, 0x41, 0x44, 0x53, 0x57 };
            for (int i = 0; i < keys.Length; i++)
            {
                if ((GetAsyncKeyState(keys[i]) & 0x8000) != 0) return true;
            }
            return false;
        }

        private static string BuildSnapshotJson(int parentPid, bool includeIcons)
        {
            int scrW = Math.Max(1, GetSystemMetrics(SM_CXSCREEN));
            int scrH = Math.Max(1, GetSystemMetrics(SM_CYSCREEN));
            IntPtr fgHwnd = GetForegroundWindow();

            POINT pt;
            GetCursorPos(out pt);
            bool lmb = (GetAsyncKeyState(0x01) & 0x8000) != 0;
            bool rmb = (GetAsyncKeyState(0x02) & 0x8000) != 0;
            bool keyDown = IsAnyCommonKeyDown();
            _lastUserInputActive = lmb || rmb || keyDown;

            var winSb = new StringBuilder(1536);
            winSb.Append('[');
            int zOrder = 0;
            int added = 0;
            bool fullscreenBusy = false;

            EnumWindows((hWnd, lParam) =>
            {
                if (added >= 14) return false;
                if (!IsWindowVisible(hWnd) || IsIconic(hWnd)) return true;

                int cloaked = 0;
                if (DwmGetWindowAttribute(hWnd, DWMWA_CLOAKED, out cloaked, Marshal.SizeOf(typeof(int))) == 0 && cloaked != 0)
                    return true;

                int exStyle = GetWindowLong(hWnd, GWL_EXSTYLE);
                if ((exStyle & WS_EX_TOOLWINDOW) != 0) return true;
                if ((exStyle & WS_EX_NOACTIVATE) != 0) return true;

                int tLen = GetWindowTextLength(hWnd);
                if (tLen <= 0) return true;

                uint pid = 0;
                GetWindowThreadProcessId(hWnd, out pid);
                if (parentPid > 0 && (int)pid == parentPid) return true;

                string proc = GetProcessNameCached(pid);
                if (string.IsNullOrEmpty(proc) || IgnoredProcs.Contains(proc)) return true;

                var titleBuf = new StringBuilder(Math.Min(tLen + 1, 140));
                GetWindowText(hWnd, titleBuf, titleBuf.Capacity);
                string title = titleBuf.ToString().Trim();
                if (title.Length == 0) return true;
                if (title.IndexOf("Lumia Desktop Pet", StringComparison.OrdinalIgnoreCase) >= 0) return true;

                var clsBuf = new StringBuilder(64);
                GetClassName(hWnd, clsBuf, clsBuf.Capacity);
                string cls = clsBuf.ToString();
                if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd")
                    return true;
                if (proc.Equals("explorer", StringComparison.OrdinalIgnoreCase) &&
                    (title.Equals("Program Manager", StringComparison.OrdinalIgnoreCase) ||
                     title.Equals("Task Switching", StringComparison.OrdinalIgnoreCase)))
                    return true;

                RECT rc;
                if (DwmGetWindowAttribute(hWnd, DWMWA_EXTENDED_FRAME_BOUNDS, out rc, Marshal.SizeOf(typeof(RECT))) != 0)
                {
                    if (!GetWindowRect(hWnd, out rc)) return true;
                }

                int w = rc.Right - rc.Left;
                int h = rc.Bottom - rc.Top;
                if (w < 160 || h < 90) return true;

                bool isMax = IsZoomed(hWnd) || (rc.Top <= 6 && w >= scrW - 16);
                bool isFs = (rc.Left <= 2 && rc.Top <= 2 && w >= scrW - 2 && h >= scrH - 2);
                if (isFs && hWnd == fgHwnd) fullscreenBusy = true;

                if (title.Length > 64) title = title.Substring(0, 64);
                if (added > 0) winSb.Append(',');
                winSb.Append("{\"id\":").Append(hWnd.ToInt64())
                     .Append(",\"p\":\"").Append(EscapeJson(proc))
                     .Append("\",\"t\":\"").Append(EscapeJson(title))
                     .Append("\",\"x\":").Append(rc.Left)
                     .Append(",\"y\":").Append(rc.Top)
                     .Append(",\"w\":").Append(w)
                     .Append(",\"h\":").Append(h)
                     .Append(",\"z\":").Append(zOrder)
                     .Append(",\"m\":").Append(isMax ? "true" : "false")
                     .Append(",\"f\":").Append(isFs ? "true" : "false")
                     .Append(",\"a\":").Append(hWnd == fgHwnd ? "true" : "false")
                     .Append('}');
                zOrder++;
                added++;
                return true;
            }, IntPtr.Zero);

            winSb.Append(']');
            _lastFullscreenBusy = fullscreenBusy;

            var sb = new StringBuilder(winSb.Length + 512);
            sb.Append("{\"c\":{\"x\":").Append(pt.X)
              .Append(",\"y\":").Append(pt.Y)
              .Append(",\"l\":").Append(lmb ? "true" : "false")
              .Append(",\"r\":").Append(rmb ? "true" : "false")
              .Append(",\"k\":").Append(keyDown ? "true" : "false")
              .Append("},\"fs\":").Append(fullscreenBusy ? "true" : "false")
              .Append(",\"w\":").Append(winSb);
            if (includeIcons)
            {
                sb.Append(",\"i\":").Append(_cachedIconsJson);
            }
            sb.Append('}');
            return sb.ToString();
        }

        private static bool IsParentAlive(int parentPid)
        {
            if (parentPid <= 0) return true;
            try
            {
                using (var p = Process.GetProcessById(parentPid))
                {
                    return !p.HasExited;
                }
            }
            catch
            {
                return false;
            }
        }

        [STAThread]
        private static void Main(string[] args)
        {
            try { Console.OutputEncoding = Encoding.UTF8; } catch { }
            // Enable Per-Monitor DPI v2 so coordinates match Godot's exact physical pixels on Windows 11!
            try
            {
                if (!SetProcessDpiAwarenessContext(new IntPtr(-4)))
                    SetProcessDPIAware();
            }
            catch
            {
                try { SetProcessDPIAware(); } catch { }
            }

            bool once = false;
            int port = 0;
            int cmdPort = 0;
            int parentPid = 0;
            int intervalMs = 80;
            long petHwndRaw = 0;

            for (int i = 0; i < args.Length; i++)
            {
                string a = args[i];
                if (a == "--once") once = true;
                else if (a == "--port" && i + 1 < args.Length) int.TryParse(args[++i], out port);
                else if (a == "--cmd-port" && i + 1 < args.Length) int.TryParse(args[++i], out cmdPort);
                else if (a == "--parent-pid" && i + 1 < args.Length) int.TryParse(args[++i], out parentPid);
                else if (a == "--pet-hwnd" && i + 1 < args.Length) long.TryParse(args[++i], out petHwndRaw);
                else if (a == "--interval" && i + 1 < args.Length) int.TryParse(args[++i], out intervalMs);
            }
            intervalMs = Math.Max(40, Math.Min(500, intervalMs));
            if (petHwndRaw != 0)
            {
                ApplyWindowClickThrough(new IntPtr(petHwndRaw), true);
            }

            if (once)
            {
                _cachedIconsJson = ScanDesktopIconsViaUIA();
                Console.WriteLine(BuildSnapshotJson(parentPid, true));
                return;
            }

            if (port <= 0)
            {
                Console.Error.WriteLine("Usage: desktop_sensor.exe --port <udpPort> [--cmd-port <cmdPort>] [--parent-pid <pid>] [--once]");
                return;
            }

            // Dedicated low-priority STA thread for official Microsoft UIA desktop icon scanning (~every 1.8s)
            var iconThread = new Thread(() =>
            {
                while (_running)
                {
                    _cachedIconsJson = ScanDesktopIconsViaUIA();
                    for (int s = 0; s < 18 && _running; s++) Thread.Sleep(100);
                }
            });
            iconThread.SetApartmentState(ApartmentState.STA);
            iconThread.IsBackground = true;
            iconThread.Start();

            // Optional safe UDP command listener (`nudge dx dy` | `quit`)
            Thread cmdThread = null;
            UdpClient cmdClient = null;
            if (cmdPort > 0)
            {
                try
                {
                    cmdClient = new UdpClient(new IPEndPoint(IPAddress.Loopback, cmdPort));
                    cmdClient.Client.ReceiveTimeout = 500;
                    cmdThread = new Thread(() =>
                    {
                        var remote = new IPEndPoint(IPAddress.Any, 0);
                        while (_running)
                        {
                            try
                            {
                                byte[] data = cmdClient.Receive(ref remote);
                                string msg = Encoding.UTF8.GetString(data).Trim();
                                if (msg == "quit")
                                {
                                    _running = false;
                                    break;
                                }
                                if (msg.StartsWith("clickthrough "))
                                {
                                    string[] parts = msg.Split(' ');
                                    long rawHwnd;
                                    int enable;
                                    if (parts.Length >= 3 && long.TryParse(parts[1], out rawHwnd) && int.TryParse(parts[2], out enable))
                                    {
                                        ApplyWindowClickThrough(new IntPtr(rawHwnd), enable != 0);
                                    }
                                    continue;
                                }
                            }
                            catch (SocketException)
                            {
                                // Receive timeout, check _running
                            }
                            catch
                            {
                            }
                        }
                    });
                    cmdThread.IsBackground = true;
                    cmdThread.Start();
                }
                catch
                {
                    cmdClient = null;
                }
            }

            using (var udp = new UdpClient())
            {
                var target = new IPEndPoint(IPAddress.Loopback, port);
                int tick = 0;
                while (_running)
                {
                    if ((tick % 12) == 0 && !IsParentAlive(parentPid))
                    {
                        _running = false;
                        break;
                    }
                    try
                    {
                        // Include desktop icons every ~1.2s (every 15 ticks) to keep UDP packets tiny & fast!
                        bool sendIcons = (tick % 15) == 0;
                        string json = BuildSnapshotJson(parentPid, sendIcons);
                        byte[] payload = Encoding.UTF8.GetBytes(json);
                        if (payload.Length < 60000)
                        {
                            udp.Send(payload, payload.Length, target);
                        }
                    }
                    catch
                    {
                    }
                    tick++;
                    Thread.Sleep(intervalMs);
                }
            }

            if (cmdClient != null)
            {
                try { cmdClient.Close(); } catch { }
            }
        }
    }
}
