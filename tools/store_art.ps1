# Store pictures from promo/: icon 512, covers 800x470 (ru, en), web/icon.png and web/emblem.png (loading screen).
#   powershell -ExecutionPolicy Bypass -File tools/store_art.ps1
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Text;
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
  public static void Title(Bitmap b, string text, string font, float cx, float cy, float size, float maxW) {
    using (var fonts = new PrivateFontCollection()) using (var g = Graphics.FromImage(b)) using (var p = new GraphicsPath()) {
      fonts.AddFontFile(font); g.SmoothingMode = SmoothingMode.AntiAlias;
      p.AddString(text, fonts.Families[0], (int)FontStyle.Bold, size, new PointF(0, 0), StringFormat.GenericTypographic);
      var r = p.GetBounds(); float k = Math.Min(1, maxW / r.Width);
      using (var m = new Matrix()) { m.Translate(cx, cy); m.Scale(k, k); m.Translate(-(r.X + r.Width / 2), -(r.Y + r.Height / 2)); p.Transform(m); }
      r = p.GetBounds();
      using (var pen = new Pen(Color.FromArgb(255, 30, 18, 24), 9) { LineJoin = LineJoin.Round }) g.DrawPath(pen, p);
      using (var br = new LinearGradientBrush(RectangleF.Inflate(r, 2, 2), Color.FromArgb(255, 255, 232, 170), Color.FromArgb(255, 214, 150, 70), 90f)) g.FillPath(br, p);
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
Save-Art ([Art]::Fit($wide, 800, 470)) 'store\cover_en_800x470.png'
# the ribbon is a shallow arc: its edges sink towards the ends
$mid = 1430
[Func[int,int]]$top = { param($x) 621 + [int](0.0000 * ($x - $mid) * ($x - $mid)) }
[Func[int,int]]$bottom = { param($x) 693 + [int](0.0000 * ($x - $mid) * ($x - $mid)) }
$ru = $wide.Clone([System.Drawing.Rectangle]::new(0, 0, $wide.Width, $wide.Height), [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
[Art]::ClearRibbon($ru, 1200, 1660, $top, $bottom)
[Art]::Title($ru, ([string]::Join('', [char[]](0x411,0x418,0x422,0x412,0x410,0x20,0x41A,0x420,0x418,0x421,0x422,0x410,0x41B,0x41B,0x41E,0x412))), (Join-Path $root 'main\assets\fonts\Nunito-Black.ttf'), $mid, 657, 60, 500)
Save-Art ([Art]::Fit($ru, 800, 470)) 'store\cover_ru_800x470.png'
Save-Art $ru 'promo\gem_vanguard_landscape_ru_1920x1080.png'
$icon.Dispose(); $wide.Dispose()
