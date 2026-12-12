# Builds a guide video from a folder made by tour_test.dart (numbered PNG frames, steps.json,
# cursor.png): one PowerPoint slide per frame, with a caption band, a step number, a red box
# around what to click and a mouse pointer moving to it. Saves the editable .pptx next to the MP4,
# so captions can be changed (or a narration recorded in PowerPoint) and the video exported again.
#
#   powershell -ExecutionPolicy Bypass -File build_video.ps1 -Dir <frames folder> -Out <file.mp4>
#
# Needs PowerPoint (2013 or later). This file stays ASCII: the captions come from steps.json.
param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [Parameter(Mandatory = $true)][string]$Out,
  [int]$Height = 1080
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture

$Dir = (Resolve-Path $Dir).Path
$Out = [IO.Path]::GetFullPath($Out)
$pptx = [IO.Path]::ChangeExtension($Out, '.pptx')
$null = New-Item -ItemType Directory -Force (Split-Path $Out)
$spec = Get-Content -Raw -Encoding UTF8 (Join-Path $Dir 'steps.json') | ConvertFrom-Json
$cursorPng = Join-Path $Dir 'cursor.png'

# Slide size in points (16:9); frames are 1920 x 1080.
$W = 960.0
$H = 540.0

# Colours are BGR for Office: red D52B1E, navy 18323A, white.
$red = 0x1E2BD5
$navy = 0x3A3218
$white = 0xFFFFFF

function Get-ReadSeconds([string]$text) {
  # about three words a second, never shorter than 3.5 s nor longer than 10 s
  $s = 1.5 + $text.Length / 18.0
  return [Math]::Min(10.0, [Math]::Max(3.5, $s))
}

function Set-Timing($slide, [double]$seconds) {
  $t = $slide.SlideShowTransition
  $t.EntryEffect = 3849          # ppEffectFadeSmoothly
  $t.Duration = 0.5
  $t.AdvanceOnClick = 0
  $t.AdvanceOnTime = -1
  $t.AdvanceTime = $seconds
}

function Add-Caption($slide, [string]$text, [int]$number, [bool]$top) {
  $band = $slide.Shapes.AddShape(5, 24, 0, $W - 48, 40)   # rounded rectangle
  $band.Adjustments.Item(1) = 0.16
  $band.Line.Visible = 0
  $band.Fill.ForeColor.RGB = $navy
  $band.Fill.Transparency = 0.06
  $band.Shadow.Visible = 0
  $tf = $band.TextFrame
  $tf.WordWrap = -1
  $tf.MarginLeft = 66
  $tf.MarginRight = 22
  $tf.MarginTop = 12
  $tf.MarginBottom = 12
  $tf.VerticalAnchor = 3          # middle
  $tr = $tf.TextRange
  $tr.Text = $text
  $tr.Font.Name = 'Segoe UI Semibold'
  $tr.Font.Size = 19
  $tr.Font.Color.RGB = $white
  $tr.ParagraphFormat.Alignment = 1
  $tf.AutoSize = 1                # shape grows with the text
  if ($band.Height -lt 52) { $tf.AutoSize = 0; $band.Height = 52 }
  $y = 18.0
  if (-not $top) { $y = $H - 18 - $band.Height }
  $band.Top = [single]$y

  $badge = $slide.Shapes.AddShape(9, $band.Left + 16, $band.Top + ($band.Height - 36) / 2, 36, 36)   # oval
  $badge.Line.Visible = 0
  $badge.Fill.ForeColor.RGB = $red
  $badge.Shadow.Visible = 0
  $btf = $badge.TextFrame
  $btf.MarginLeft = 0; $btf.MarginRight = 0; $btf.MarginTop = 0; $btf.MarginBottom = 0
  $btf.WordWrap = 0
  $btf.VerticalAnchor = 3
  $btr = $btf.TextRange
  $btr.Text = [string]$number
  $btr.Font.Name = 'Segoe UI'
  $btr.Font.Bold = -1
  $btr.Font.Size = 17
  $btr.Font.Color.RGB = $white
  $btr.ParagraphFormat.Alignment = 2
}

function Add-SideCaption($slide, [string]$text, [int]$number) {
  # phone frames: the caption sits on the dark left half
  $badge = $slide.Shapes.AddShape(9, 90, 170, 48, 48)
  $badge.Line.Visible = 0
  $badge.Fill.ForeColor.RGB = $red
  $badge.Shadow.Visible = 0
  $btf = $badge.TextFrame
  $btf.MarginLeft = 0; $btf.MarginRight = 0; $btf.MarginTop = 0; $btf.MarginBottom = 0
  $btf.WordWrap = 0
  $btr = $btf.TextRange
  $btr.Text = [string]$number
  $btr.Font.Name = 'Segoe UI'
  $btr.Font.Bold = -1
  $btr.Font.Size = 22
  $btr.Font.Color.RGB = $white
  $btr.ParagraphFormat.Alignment = 2
  $badge.TextFrame.VerticalAnchor = 3

  $box = $slide.Shapes.AddTextbox(1, 84, 236, 470, 200)
  $tf = $box.TextFrame
  $tf.WordWrap = -1
  $tr = $tf.TextRange
  $tr.Text = $text
  $tr.Font.Name = 'Segoe UI Semibold'
  $tr.Font.Size = 28
  $tr.Font.Color.RGB = $white
  $tr.ParagraphFormat.Alignment = 1
  $tr.ParagraphFormat.SpaceWithin = 1.1
}

function Add-Box($slide, $b) {
  $x = [Math]::Max(2.0, [double]$b[0] * $W)
  $y = [Math]::Max(2.0, [double]$b[1] * $H)
  $w = [Math]::Min($W - 2 - $x, [double]$b[2] * $W)
  $h = [Math]::Min($H - 2 - $y, [double]$b[3] * $H)
  $box = $slide.Shapes.AddShape(5, $x, $y, $w, $h)
  $box.Adjustments.Item(1) = [Math]::Min(0.5, 8 / [Math]::Max(1, [Math]::Min($w, $h)))
  $box.Fill.Visible = 0
  $box.Line.ForeColor.RGB = $red
  $box.Line.Weight = 3.5
  $box.Shadow.Visible = 0
  $box.Glow.Color.RGB = $red
  $box.Glow.Radius = 9
  $box.Glow.Transparency = 0.55
  return $box
}

function Format-Num([double]$v) { return $v.ToString('0.#####', $inv) }

$wasRunning = @(Get-Process POWERPNT -ErrorAction SilentlyContinue).Count -gt 0
$ppt = New-Object -ComObject PowerPoint.Application
$pres = $ppt.Presentations.Add(0)
try {
  $pres.PageSetup.SlideWidth = $W
  $pres.PageSetup.SlideHeight = $H

  $number = 0
  $cursorAt = $null     # where the pointer was left on the previous slide (points)
  $index = 0
  $total = $spec.steps.Count
  foreach ($step in $spec.steps) {
    $index++
    $slide = $pres.Slides.Add($index, 12)
    $null = $slide.Shapes.AddPicture((Join-Path $Dir $step.image), 0, -1, 0, 0, $W, $H)
    if ($step.kind -eq 'card') {
      Set-Timing $slide $(if ($index -eq $total) { 5.0 } else { 4.0 })
      $cursorAt = $null
      continue
    }
    $number++
    $boxes = @($step.boxes)
    $seq = $slide.TimeLine.MainSequence
    $anim = 0.0
    if ($step.kind -eq 'phone') {
      Add-SideCaption $slide $step.caption $number
      $cursorAt = $null
    } else {
      $low = $false
      foreach ($b in $boxes) { if ($b[1] + $b[3] -gt 0.74) { $low = $true } }
      Add-Caption $slide $step.caption $number $low
    }
    $shapes = @(foreach ($b in $boxes) { Add-Box $slide $b })
    if ($step.kind -eq 'screen' -and $boxes.Count -gt 0) {
      # the pointer moves to the last box, then the boxes appear
      $last = $boxes[$boxes.Count - 1]
      # (in PowerShell a comma binds tighter than *, hence the parentheses)
      $tip = @((([double]$last[0] + [double]$last[2] * 0.5) * $W), (([double]$last[1] + [double]$last[3] * 0.6) * $H))
      $from = if ($null -ne $cursorAt) { $cursorAt } else { @(($W * 0.62), ($H * 0.62)) }
      # cursor.png is 64 px with the tip at (8, 6); drawn 26 pt wide
      $size = 26.0
      $ox = 8 / 64 * $size
      $oy = 6 / 64 * $size
      $pointer = $slide.Shapes.AddPicture($cursorPng, 0, -1, $from[0] - $ox, $from[1] - $oy, $size, $size)
      # a motion path effect (not an entrance), so the pointer shows before it starts moving
      $move = $seq.AddEffect($pointer, 127, 0, 2)        # msoAnimEffectPathDown, with the slide
      $dx = ($tip[0] - $from[0]) / $W
      $dy = ($tip[1] - $from[1]) / $H
      $move.Behaviors.Item(1).MotionEffect.Path = 'M 0 0 L ' + (Format-Num $dx) + ' ' + (Format-Num $dy) + ' E'
      $move.Timing.Duration = 0.9
      $move.Timing.TriggerDelayTime = 0.3
      $move.Timing.Accelerate = 0.3
      $move.Timing.Decelerate = 0.5
      $anim = 1.2
      $cursorAt = $tip
    }
    foreach ($s in $shapes) {
      $fade = $seq.AddEffect($s, 10, 0, 3)               # fade, after the previous one
      $fade.Timing.Duration = 0.4
      $anim += 0.4
    }
    Set-Timing $slide ($anim + (Get-ReadSeconds $step.caption))
  }

  $pres.SaveAs($pptx)
  if (Test-Path $Out) { Remove-Item $Out }
  $pres.CreateVideo($Out, $true, 5, $Height, 30, 85)
  $deadline = (Get-Date).AddMinutes(20)
  do {
    Start-Sleep -Seconds 2
    $status = $pres.CreateVideoStatus      # 1 in progress, 2 queued, 3 done, 4 failed
  } while (($status -eq 1 -or $status -eq 2) -and (Get-Date) -lt $deadline)
  if ($status -ne 3) { throw "PowerPoint could not export the video (status $status)." }
  $item = Get-Item $Out
  '{0}: {1} slides, {2:N1} MB' -f $item.Name, $pres.Slides.Count, ($item.Length / 1MB)
} finally {
  $pres.Close()
  if (-not $wasRunning) { $ppt.Quit() }
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($ppt)
}
