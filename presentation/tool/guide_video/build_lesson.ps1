# Builds one narrated guide video from a lesson folder written by Guide.saveVideo
# (tool/guide_kit/guide_kit.dart): numbered 1920 x 1080 PNGs and lesson.json, which says what the
# voice reads on each. Each line is spoken offline, by default by Piper with a Vietnamese female
# voice (setup_piper.ps1 installs both), with -Engine windows by a Windows voice; it is put on its
# slide in PowerPoint, and the slide lasts as long as its line. Saves the .pptx next to the MP4, so
# a line can be recorded again by hand in PowerPoint and the video exported again.
#
#   powershell -ExecutionPolicy Bypass -File build_lesson.ps1 -Dir <lesson folder> -Out <file.mp4>
#
# Needs PowerPoint (2013 or later). -Engine windows needs a Vietnamese Windows voice ("Microsoft An",
# a man: Settings > Time & language > Speech > Add voices > Vietnamese); -AnyVoice then uses the
# first voice found instead, to try the script on a machine without one. This file stays ASCII: the
# lines come from lesson.json.
param(
  [Parameter(Mandatory = $true)][string]$Dir,
  [Parameter(Mandatory = $true)][string]$Out,
  [ValidateSet('piper', 'windows')][string]$Engine = 'piper',
  [string]$PiperDir = $(if (Test-Path 'D:\Tools\piper') { 'D:\Tools\piper' } else { Join-Path $env:LOCALAPPDATA 'piper' }),
  [double]$LengthScale = 1.0,
  [string]$Language = 'vi-VN',
  [double]$Rate = 1.0,
  [switch]$AnyVoice,
  [int]$Height = 1080
)
$ErrorActionPreference = 'Stop'

$Dir = (Resolve-Path $Dir).Path
$Out = [IO.Path]::GetFullPath($Out)
$pptx = [IO.Path]::ChangeExtension($Out, '.pptx')
$null = New-Item -ItemType Directory -Force (Split-Path $Out)
$spec = Get-Content -Raw -Encoding UTF8 (Join-Path $Dir 'lesson.json') | ConvertFrom-Json

# ------------------------------------------------------------------ the voice

# The length in seconds of the WAV file $bytes. RIFF: the byte rate is in "fmt ", the length of the
# sound is the size of "data".
function Get-WavSeconds([byte[]]$bytes, [string]$text) {
  $rate = 0; $data = 0; $at = 12
  while ($at + 8 -le $bytes.Length) {
    $id = [Text.Encoding]::ASCII.GetString($bytes, $at, 4)
    $len = [BitConverter]::ToUInt32($bytes, $at + 4)
    if ($id -eq 'fmt ') { $rate = [BitConverter]::ToUInt32($bytes, $at + 16) }
    if ($id -eq 'data') { $data = [Math]::Min([double]$len, [double]($bytes.Length - $at - 8)); break }
    $at += 8 + $len + ($len % 2)
  }
  if ($rate -le 0 -or $data -le 0) { throw "Unreadable speech for: $text" }
  return $data / $rate
}

if ($Engine -eq 'piper') {
  $piper = Join-Path $PiperDir 'piper\piper.exe'
  $model = Join-Path $PiperDir 'voices\vi_VN-vais1000-medium-p12.onnx'
  if (-not (Test-Path $piper) -or -not (Test-Path $model)) {
    throw "Piper or its voice is missing in $PiperDir. Run tool/guide_video/setup_piper.ps1 first."
  }
  "Voice: Piper, $(Split-Path $model -Leaf)"
  $utf8 = New-Object Text.UTF8Encoding $false
  # Speaks $text into $wav and returns its length in seconds. Piper reads one line from stdin, as
  # UTF-8 bytes: the line goes through a file, never through a PowerShell pipe.
  function Save-Speech([string]$text, [string]$wav) {
    $txt = [IO.Path]::ChangeExtension($wav, '.txt')
    [IO.File]::WriteAllText($txt, ($text -replace '\s+', ' ').Trim() + "`n", $utf8)
    if (Test-Path $wav) { Remove-Item $wav }
    $log = & cmd /c "`"$piper`" -m `"$model`" --length_scale $LengthScale -f `"$wav`" < `"$txt`" 2>&1"
    if (-not (Test-Path $wav)) { throw "Piper made no sound for: $text`n$($log -join "`n")" }
    return Get-WavSeconds ([IO.File]::ReadAllBytes($wav)) $text
  }
} else {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null = [Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType = WindowsRuntime]
  $null = [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType = WindowsRuntime]
  $asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
  } | Select-Object -First 1

  function Wait-Op($op, [Type]$type) {
    $task = $asTask.MakeGenericMethod($type).Invoke($null, @($op))
    $null = $task.Wait(-1)
    return $task.Result
  }

  $voices = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices
  $voice = $voices | Where-Object { $_.Language -eq $Language } | Select-Object -First 1
  if ($null -eq $voice) {
    if (-not $AnyVoice) {
      $names = ($voices | ForEach-Object { $_.DisplayName + ' (' + $_.Language + ')' }) -join ', '
      throw "No $Language voice is installed (found: $names). Add one in Settings > Time & language > Speech > Add voices."
    }
    $voice = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::DefaultVoice
  }
  $synth = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
  $synth.Voice = $voice
  $synth.Options.SpeakingRate = $Rate
  "Voice: $($voice.DisplayName) ($($voice.Language))"

  # Speaks $text into $wav and returns its length in seconds.
  function Save-Speech([string]$text, [string]$wav) {
    $stream = Wait-Op ($synth.SynthesizeTextToStreamAsync($text)) ([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
    $size = [uint32]$stream.Size
    $reader = New-Object Windows.Storage.Streams.DataReader($stream.GetInputStreamAt(0))
    $null = Wait-Op ($reader.LoadAsync($size)) ([uint32])
    $bytes = New-Object byte[] $size
    $reader.ReadBytes($bytes)
    $reader.Dispose()
    $stream.Dispose()
    [IO.File]::WriteAllBytes($wav, $bytes)
    return Get-WavSeconds $bytes $text
  }
}

$audio = Join-Path $Dir 'audio'
$null = New-Item -ItemType Directory -Force $audio
$lines = @()
foreach ($slide in $spec.slides) {
  $wav = Join-Path $audio ([IO.Path]::ChangeExtension($slide.png, '.wav'))
  $seconds = Save-Speech $slide.say $wav
  $lines += , @($slide.png, $wav, $seconds)
}

# ------------------------------------------------------------------ the slides

# Slide size in points (16:9); frames are 1920 x 1080.
$W = 960.0
$H = 540.0

$wasRunning = @(Get-Process POWERPNT -ErrorAction SilentlyContinue).Count -gt 0
$ppt = New-Object -ComObject PowerPoint.Application
$pres = $ppt.Presentations.Add(0)
try {
  $pres.PageSetup.SlideWidth = $W
  $pres.PageSetup.SlideHeight = $H
  $total = 0.0
  $index = 0
  foreach ($line in $lines) {
    $index++
    $slide = $pres.Slides.Add($index, 12)     # ppLayoutBlank
    $null = $slide.Shapes.AddPicture((Join-Path $Dir $line[0]), 0, -1, 0, 0, $W, $H)
    # the voice: off the slide, so it never shows; it starts with the slide
    $sound = $slide.Shapes.AddMediaObject2($line[1], 0, -1, $W + 20, 20, 24, 24)
    $play = $slide.TimeLine.MainSequence.AddEffect($sound, 83, 0, 2)   # msoAnimEffectMediaPlay, with the slide
    $play.Timing.TriggerDelayTime = 0.4
    # a short rest after the voice; the last slide stays a little longer
    $seconds = 0.4 + $line[2] + $(if ($index -eq $lines.Count) { 2.0 } else { 1.0 })
    $t = $slide.SlideShowTransition
    $t.EntryEffect = 3849          # ppEffectFadeSmoothly
    $t.Duration = 0.5
    $t.AdvanceOnClick = 0
    $t.AdvanceOnTime = -1
    $t.AdvanceTime = $seconds
    $total += $seconds + 0.5
  }

  $pres.SaveAs($pptx)
  if (Test-Path $Out) { Remove-Item $Out }
  $pres.CreateVideo($Out, $true, 5, $Height, 30, 85)
  $deadline = (Get-Date).AddMinutes(30)
  do {
    Start-Sleep -Seconds 2
    $status = $pres.CreateVideoStatus      # 1 in progress, 2 queued, 3 done, 4 failed
  } while (($status -eq 1 -or $status -eq 2) -and (Get-Date) -lt $deadline)
  if ($status -ne 3) { throw "PowerPoint could not export the video (status $status)." }
  $item = Get-Item $Out
  '{0}: {1} slides, about {2}:{3:00}, {4:N1} MB' -f $item.Name, $pres.Slides.Count, [Math]::Floor($total / 60), ($total % 60), ($item.Length / 1MB)
} finally {
  $pres.Close()
  if (-not $wasRunning) { $ppt.Quit() }
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($ppt)
}
