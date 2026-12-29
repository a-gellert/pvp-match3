# Store pictures from promo/: icon 512, cover 800x470 (one for all languages: the title must be
# the same everywhere, so nothing but "Gem Vanguard" is written on it), web/icon.png and web/emblem.png (loading screen).
#   powershell -ExecutionPolicy Bypass -File tools/store_art.ps1
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Drawing2D;
public static class Art {
  public static Bitmap Fit(Bitmap src, int w, int h) {
    float k = Math.Max(w / (float)src.Width, h / (float)src.Height);
    float cw = w / k, ch = h / k;
    var b = new Bitmap(w, h);
    using (var g = Graphics.FromImage(b)) {
      g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
      g.DrawImage(src, new Rectangle(0, 0, w, h), (src.Width - cw) / 2, (src.Height - ch) / 2, cw, ch, GraphicsUnit.Pixel);
    }
    return b;
  }
  // Clears the words on the ribbon: every column is filled between two clean pixels above and below the text.
  public static void ClearRibbon(Bitmap b, int x0, int x1, Func<int, int> top, Func<int, int> bottom) {
    for (int x = x0; x <= x1; x++) {
      int a = top(x), z = bottom(x); Color c = b.GetPixel(x, a), d = b.GetPixel(x, z);
      for (int y = a; y <= z; y++) {
        float t = (y - a) / (float)(z - a);
        b.SetPixel(x, y, Color.FromArgb((int)(c.R + (d.R - c.R) * t), (int)(c.G + (d.G - c.G) * t), (int)(c.B + (d.B - c.B) * t)));
      }
    }
  }
  // Five gold crystals instead of the words.
  public static void Crystals(Bitmap b, float cx, float cy) {
    float[] at = { -170, -92, 0, 92, 170 }, size = { 13, 18, 27, 18, 13 };
    using (var g = Graphics.FromImage(b)) {
      g.SmoothingMode = SmoothingMode.AntiAlias;
      for (int i = 0; i < at.Length; i++) {
        float x = cx + at[i], h = size[i], w = h * 0.72f;
        var all = new[] { new PointF(x, cy - h), new PointF(x + w, cy), new PointF(x, cy + h), new PointF(x - w, cy) };
        var lit = new[] { all[0], new PointF(x, cy + h * 0.15f), all[3] };
        using (var pen = new Pen(Color.FromArgb(255, 30, 18, 24), 8) { LineJoin = LineJoin.Round }) g.DrawPolygon(pen, all);
        using (var br = new LinearGradientBrush(new RectangleF(x - w - 1, cy - h - 1, 2 * w + 2, 2 * h + 2), Color.FromArgb(255, 255, 226, 150), Color.FromArgb(255, 196, 128, 52), 90f)) g.FillPolygon(br, all);
        using (var br = new SolidBrush(Color.FromArgb(120, 255, 250, 225))) g.FillPolygon(br, lit);
      }
    }
  }
}
'@
function Save-Art($bmp, $rel) {
  $to = Join-Path $root $rel; New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
  $bmp.Save($to, [System.Drawing.Imaging.ImageFormat]::Png); "{0}  {1}x{2}  {3:N0} KB" -f $rel, $bmp.Width, $bmp.Height, ((Get-Item $to).Length / 1KB); $bmp.Dispose()
}
$icon = [System.Drawing.Bitmap]::FromFile((Join-Path $root 'promo\icon_800x800.png'))
Save-Art ([Art]::Fit($icon, 512, 512)) 'store\icon_512.png'
Save-Art ([Art]::Fit($icon, 128, 128)) 'web\icon.png'
Save-Art ([Art]::Fit($icon, 300, 300)) 'web\emblem.png'
$wide = New-Object System.Drawing.Bitmap (Join-Path $root 'promo\gem_vanguard_landscape_1920x1080.png')
$cover = $wide.Clone([System.Drawing.Rectangle]::new(0, 0, $wide.Width, $wide.Height), [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
[Func[int,int]]$top = { param($x) 621 }
[Func[int,int]]$bottom = { param($x) 693 }
[Art]::ClearRibbon($cover, 1200, 1660, $top, $bottom)
[Art]::Crystals($cover, 1430, 657)
Save-Art ([Art]::Fit($cover, 800, 470)) 'store\cover_800x470.png'
$cover.Dispose()
$icon.Dispose(); $wide.Dispose()
