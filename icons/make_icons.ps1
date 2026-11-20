param([Parameter(Mandatory)][string]$OutDir)
# Draws the No Screensaver icon (monitor + open eye; paused = grey screen + closed eye)
# and writes multi-size .ico files plus PNG logos. Geometry is in a 256x256 unit space.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $OutDir | Out-Null

function C([string]$hex) { [System.Drawing.ColorTranslator]::FromHtml($hex) }

function New-RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
  $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
  $d = 2 * $r
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  $p
}

function New-Pen([string]$hex, [float]$width) {
  $pen = [System.Drawing.Pen]::new((C $hex), $width)
  $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
  $pen
}

function Render-Icon([int]$size, [bool]$paused) {
  $bmp = [System.Drawing.Bitmap]::new($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'
  $g.PixelOffsetMode = 'HighQuality'
  $g.CompositingQuality = 'HighQuality'
  $g.Clear([System.Drawing.Color]::Transparent)
  $g.ScaleTransform($size / 256.0, $size / 256.0)
  $tiny = $size -le 24

  # Stand
  $neck = [System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(110, 190), [System.Drawing.PointF]::new(146, 190),
    [System.Drawing.PointF]::new(156, 218), [System.Drawing.PointF]::new(100, 218))
  $g.FillPolygon([System.Drawing.SolidBrush]::new((C '#607D8B')), $neck)
  $g.FillPath([System.Drawing.SolidBrush]::new((C '#4E6370')), (New-RoundRect 70 212 116 22 11))

  # Monitor body
  $body = New-RoundRect 12 22 232 172 24
  $bodyBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
    [System.Drawing.PointF]::new(0, 22), [System.Drawing.PointF]::new(0, 194), (C '#5B7280'), (C '#34444F'))
  $g.FillPath($bodyBrush, $body)

  # Screen
  $bezel = if ($tiny) { 18 } else { 14 }
  $screen = New-RoundRect (12 + $bezel) (22 + $bezel) (232 - 2 * $bezel) (172 - 2 * $bezel) 12
  if ($paused) { $top = '#CFD8DC'; $bot = '#78909C' } else { $top = '#62D4FF'; $bot = '#1565C0' }
  $screenBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
    [System.Drawing.PointF]::new(0, 22 + $bezel), [System.Drawing.PointF]::new(0, 194 - $bezel), (C $top), (C $bot))
  $g.FillPath($screenBrush, $screen)

  $cx = 128; $cy = 108
  if (-not $paused) {
    # Open eye: almond, iris, pupil, highlight
    $ew = if ($tiny) { 88 } else { 80 }      # half-width
    $eh = if ($tiny) { 66 } else { 58 }      # bezier control offset (controls height)
    $eye = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $eye.AddBezier([float]($cx - $ew), $cy, [float]($cx - $ew * 0.5), [float]($cy - $eh), [float]($cx + $ew * 0.5), [float]($cy - $eh), [float]($cx + $ew), $cy)
    $eye.AddBezier([float]($cx + $ew), $cy, [float]($cx + $ew * 0.5), [float]($cy + $eh), [float]($cx - $ew * 0.5), [float]($cy + $eh), [float]($cx - $ew), $cy)
    $eye.CloseFigure()
    $g.FillPath([System.Drawing.SolidBrush]::new([System.Drawing.Color]::White), $eye)
    if (-not $tiny) { $g.DrawPath((New-Pen '#0A2540' 7), $eye) }

    $ir = if ($tiny) { 36 } else { 33 }
    $g.FillEllipse([System.Drawing.SolidBrush]::new((C '#0D3B66')), $cx - $ir, $cy - $ir, 2 * $ir, 2 * $ir)
    if (-not $tiny) {
      $g.FillEllipse([System.Drawing.SolidBrush]::new((C '#04121F')), $cx - 16, $cy - 16, 32, 32)
      $g.FillEllipse([System.Drawing.SolidBrush]::new([System.Drawing.Color]::White), $cx + 6, $cy - 22, 17, 17)
    }
  }
  else {
    # Closed eye: lower-lid curve plus lashes
    $lid = if ($tiny) { 22 } else { 14 }
    $g.DrawBezier((New-Pen '#FFFFFF' $lid), 54, 100, 92, 150, 164, 150, 202, 100)
    if (-not $tiny) {
      $lash = New-Pen '#FFFFFF' 10
      $g.DrawLine($lash, 88.6, 130, 74, 154)
      $g.DrawLine($lash, 128, 138, 128, 164)
      $g.DrawLine($lash, 167.4, 130, 182, 154)
    }
  }

  $g.Dispose()
  $bmp
}

function Get-DibEntry([System.Drawing.Bitmap]$bmp) {
  $w = $bmp.Width; $h = $bmp.Height
  $data = $bmp.LockBits([System.Drawing.Rectangle]::new(0, 0, $w, $h), 'ReadOnly', [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $stride = $data.Stride
  $buf = [byte[]]::new($stride * $h)
  [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $buf, 0, $buf.Length)
  $bmp.UnlockBits($data)

  $ms = [System.IO.MemoryStream]::new()
  $bw = [System.IO.BinaryWriter]::new($ms)
  # BITMAPINFOHEADER (height doubled for XOR + AND masks)
  $bw.Write([int]40); $bw.Write([int]$w); $bw.Write([int]($h * 2))
  $bw.Write([int16]1); $bw.Write([int16]32)
  foreach ($i in 1..6) { $bw.Write([int]0) }
  for ($y = $h - 1; $y -ge 0; $y--) { $bw.Write($buf, $y * $stride, $w * 4) }   # BGRA, bottom-up
  $maskStride = [int]([math]::Ceiling($w / 32.0) * 4)
  for ($y = $h - 1; $y -ge 0; $y--) {
    $row = [byte[]]::new($maskStride)
    for ($x = 0; $x -lt $w; $x++) {
      if ($buf[$y * $stride + $x * 4 + 3] -eq 0) { $row[$x -shr 3] = $row[$x -shr 3] -bor (0x80 -shr ($x -band 7)) }
    }
    $bw.Write($row)
  }
  $bw.Flush()
  $ms.ToArray()
}

function Write-Ico([string]$path, [int[]]$sizes, [bool]$paused) {
  $images = [System.Collections.Generic.List[byte[]]]::new()
  foreach ($s in $sizes) {
    $bmp = Render-Icon $s $paused
    if ($s -ge 256) {
      $ms = [System.IO.MemoryStream]::new(); $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $images.Add($ms.ToArray())
    }
    else { $images.Add((Get-DibEntry $bmp)) }
    $bmp.Dispose()
  }
  $fs = [System.IO.File]::Create($path)
  $bw = [System.IO.BinaryWriter]::new($fs)
  $bw.Write([int16]0); $bw.Write([int16]1); $bw.Write([int16]$sizes.Count)
  $offset = 6 + 16 * $sizes.Count
  for ($i = 0; $i -lt $sizes.Count; $i++) {
    $dim = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
    $bw.Write([byte]$dim); $bw.Write([byte]$dim); $bw.Write([byte]0); $bw.Write([byte]0)
    $bw.Write([int16]1); $bw.Write([int16]32)
    $bw.Write([int]$images[$i].Length); $bw.Write([int]$offset)
    $offset += $images[$i].Length
  }
  foreach ($img in $images) { $bw.Write($img) }
  $bw.Close()
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 256
Write-Ico (Join-Path $OutDir 'noscr.ico') $sizes $false
Write-Ico (Join-Path $OutDir 'noscr_paused.ico') $sizes $true
foreach ($s in 44, 150) {
  $b = Render-Icon $s $false; $b.Save((Join-Path $OutDir "noscr_$s.png"), [System.Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
}

# Preview sheet: icons re-read from the .ico files (proves they parse), 1x on light/dark + 4x zoom
$sheet = [System.Drawing.Bitmap]::new(900, 520)
$g = [System.Drawing.Graphics]::FromImage($sheet)
$g.Clear((C '#F3F3F3'))
$g.FillRectangle([System.Drawing.SolidBrush]::new((C '#202020')), 0, 260, 900, 260)
$g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'
$row = 0
foreach ($name in 'noscr.ico', 'noscr_paused.ico') {
  foreach ($band in 0, 1) {
    $y0 = $band * 260 + 10 + $row * 120
    $x = 10
    foreach ($s in $sizes) {
      $ico = [System.Drawing.Icon]::new((Join-Path $OutDir $name), $s, $s)
      $b = $ico.ToBitmap()
      if ($s -le 32) {
        $g.DrawImage($b, $x, $y0, $s, $s); $g.DrawImage($b, $x, $y0 + 36, $s * 2, $s * 2)
        $x += [math]::Max($s * 2, 24) + 12
      }
      elseif ($s -le 64) { $g.DrawImage($b, $x, $y0, $s, $s); $x += $s + 12 }
      else { $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($b, $x, $y0, 110, 110); $g.InterpolationMode = 'NearestNeighbor'; $x += 122 }
      $b.Dispose(); $ico.Dispose()
    }
  }
  $row++
}
$g.Dispose()
$sheet.Save((Join-Path $OutDir 'preview.png'), [System.Drawing.Imaging.ImageFormat]::Png)
Get-ChildItem $OutDir | Select-Object Name, Length | Format-Table -AutoSize | Out-String
