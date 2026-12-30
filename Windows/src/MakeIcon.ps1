using namespace System.Drawing
using namespace System.Drawing.Drawing2D
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$sizes=16,20,24,32,40,48,64,96,128,256
$ico=[IO.BinaryWriter]::new([IO.File]::Create("$PSScriptRoot\NghiMat.ico"))
$ico.Write([uint32]65536)
$ico.Write([uint16]$sizes.Count)
$offset=6+16*$sizes.Count
$frames=@()
foreach($n in $sizes){
 $bmp=[Bitmap]::new($n,$n)
 $g=[Graphics]::FromImage($bmp)
 $g.SmoothingMode=[SmoothingMode]::AntiAlias
 $g.PixelOffsetMode=[PixelOffsetMode]::HighQuality
 $g.ScaleTransform($n/256,$n/256)
 $tile=[GraphicsPath]::new()
 $tile.AddArc(5,5,116,116,180,90)
 $tile.AddArc(135,5,116,116,270,90)
 $tile.AddArc(135,135,116,116,0,90)
 $tile.AddArc(5,135,116,116,90,90)
 $tile.CloseFigure()
 $bg=[LinearGradientBrush]::new([Point]::new(0,0),[Point]::new(0,256),[Color]::FromArgb(255,202,157),[Color]::FromArgb(231,128,94))
 $g.FillPath($bg,$tile)
 $ink=[SolidBrush]::new([Color]::FromArgb(48,31,31))
 $eye=[GraphicsPath]::new()
 $eye.AddBezier(24,135,75,45,181,45,232,135)
 $eye.AddBezier(232,135,181,225,75,225,24,135)
 $g.FillPath($ink,$eye)
 $g.FillEllipse([Brushes]::FloralWhite,79,86,98,98)
 $g.FillEllipse($ink,96,103,64,64)
 $g.FillEllipse([Brushes]::FloralWhite,129,108,22,22)
 if($n -ge 24){
 $pen=[Pen]::new($ink,12)
 $pen.StartCap=$pen.EndCap=[LineCap]::Round
 $g.DrawLine($pen,128,32,128,48)
 $g.DrawLine($pen,73,44,81,58)
 $g.DrawLine($pen,183,44,175,58)
 $pen.Dispose()
 }
 $ms=[IO.MemoryStream]::new()
 $bmp.Save($ms,[Imaging.ImageFormat]::Png)
 $bytes=$ms.ToArray()
 if($n -eq 256){[IO.File]::WriteAllBytes("$PSScriptRoot\..\Results\Icon.png",$bytes)}
 $ico.Write([byte]($n%256));$ico.Write([byte]($n%256));$ico.Write([uint16]0);$ico.Write([uint16]1);$ico.Write([uint16]32)
 $ico.Write([int]$bytes.Length);$ico.Write([int]$offset)
 $offset+=$bytes.Length
 $frames+=,$bytes
 foreach($part in $ms,$tile,$eye,$ink,$bg,$g,$bmp){$part.Dispose()}
}
foreach($frame in $frames){$ico.Write([byte[]]$frame)}
$ico.Dispose()

