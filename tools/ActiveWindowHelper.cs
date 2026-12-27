using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace LumiaTools
{
    internal static class ActiveWindowHelper
    {
        [DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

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

        [STAThread]
        private static void Main()
        {
            Console.OutputEncoding = Encoding.UTF8;
            try
            {
                IntPtr hwnd = GetForegroundWindow();
                if (hwnd == IntPtr.Zero)
                {
                    Console.WriteLine("{\"process\":\"\",\"title\":\"\"}");
                    return;
                }

                var titleBuf = new StringBuilder(256);
                GetWindowText(hwnd, titleBuf, titleBuf.Capacity);
                string title = titleBuf.ToString().Trim();

                uint pid = 0;
                GetWindowThreadProcessId(hwnd, out pid);
                string procName = "";
                if (pid != 0)
                {
                    try
                    {
                        using (var p = Process.GetProcessById((int)pid))
                        {
                            procName = p.ProcessName ?? "";
                        }
                    }
                    catch
                    {
                        procName = "";
                    }
                }

                Console.WriteLine("{\"process\":\"" + EscapeJson(procName) + "\",\"title\":\"" + EscapeJson(title) + "\"}");
            }
            catch
            {
                Console.WriteLine("{\"process\":\"\",\"title\":\"\"}");
            }
        }
    }
}
