using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace LumiaTools
{
    internal static class ScreenCaptureHelper
    {
        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        private static ImageCodecInfo GetJpegEncoder()
        {
            foreach (var codec in ImageCodecInfo.GetImageEncoders())
            {
                if (codec.FormatID == ImageFormat.Jpeg.Guid) return codec;
            }
            return null;
        }

        [STAThread]
        private static int Main(string[] args)
        {
            if (args.Length < 1)
            {
                Console.Error.WriteLine("Usage: screen_capture.exe <output.jpg> [max_edge=896] [quality=82]");
                return 2;
            }

            string outPath = args[0];
            int me = 896;
            long q = 82;
            int maxEdge = (args.Length >= 2 && int.TryParse(args[1], out me)) ? Math.Max(256, Math.Min(1920, me)) : 896;
            long quality = (args.Length >= 3 && long.TryParse(args[2], out q)) ? Math.Max(40, Math.Min(95, q)) : 82;

            try
            {
                SetProcessDPIAware();
                Rectangle bounds = Screen.PrimaryScreen.Bounds;
                using (var rawBmp = new Bitmap(bounds.Width, bounds.Height, PixelFormat.Format24bppRgb))
                {
                    using (var g = Graphics.FromImage(rawBmp))
                    {
                        g.CopyFromScreen(bounds.Location, Point.Empty, bounds.Size, CopyPixelOperation.SourceCopy);
                    }

                    int targetW = bounds.Width;
                    int targetH = bounds.Height;
                    int longest = Math.Max(targetW, targetH);
                    if (longest > maxEdge)
                    {
                        double scale = (double)maxEdge / longest;
                        targetW = Math.Max(1, (int)Math.Round(targetW * scale));
                        targetH = Math.Max(1, (int)Math.Round(targetH * scale));
                    }

                    string dir = Path.GetDirectoryName(outPath);
                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);

                    using (var resized = new Bitmap(targetW, targetH, PixelFormat.Format24bppRgb))
                    {
                        using (var g2 = Graphics.FromImage(resized))
                        {
                            g2.InterpolationMode = InterpolationMode.HighQualityBicubic;
                            g2.SmoothingMode = SmoothingMode.HighQuality;
                            g2.PixelOffsetMode = PixelOffsetMode.HighQuality;
                            g2.DrawImage(rawBmp, 0, 0, targetW, targetH);
                        }

                        var encoder = GetJpegEncoder();
                        if (encoder != null)
                        {
                            using (var ep = new EncoderParameters(1))
                            {
                                ep.Param[0] = new EncoderParameter(Encoder.Quality, quality);
                                resized.Save(outPath, encoder, ep);
                            }
                        }
                        else
                        {
                            resized.Save(outPath, ImageFormat.Jpeg);
                        }
                    }

                    Console.WriteLine("{\"ok\":true,\"width\":" + targetW + ",\"height\":" + targetH + "}");
                    return 0;
                }
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine(ex.Message);
                return 1;
            }
        }
    }
}
