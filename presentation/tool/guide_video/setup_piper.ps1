# Installs the offline voice of the guide videos: Piper (https://github.com/rhasspy/piper, MIT) and
# its Vietnamese female voice vais1000 (https://huggingface.co/rhasspy/piper-voices, CC BY 4.0).
#
#   powershell -ExecutionPolicy Bypass -File tool/guide_video/setup_piper.ps1 [-Dir <folder>]
#
# The default folder is D:\Tools\piper when drive D: exists, else %LOCALAPPDATA%\piper; build_lesson.ps1
# looks in the same places. The voice was made for Piper 1.5, whose phoneme map has five
# two-letter phonemes that the Windows build (1.2) refuses; the copy *-p12.onnx.json leaves them
# out, so those diphthongs are read letter by letter. This file stays ASCII.
param([string]$Dir = $(if (Test-Path 'D:\') { 'D:\Tools\piper' } else { Join-Path $env:LOCALAPPDATA 'piper' }))
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$null = New-Item -ItemType Directory -Force (Join-Path $Dir 'voices')

$exe = Join-Path $Dir 'piper\piper.exe'
if (-not (Test-Path $exe)) {
  $zip = Join-Path $Dir 'piper_windows_amd64.zip'
  Invoke-WebRequest 'https://github.com/rhasspy/piper/releases/download/2023.11.14-2/piper_windows_amd64.zip' -OutFile $zip -UseBasicParsing
  Expand-Archive $zip -DestinationPath $Dir -Force
}

$base = 'https://huggingface.co/rhasspy/piper-voices/resolve/main/vi/vi_VN/vais1000/medium/vi_VN-vais1000-medium'
$voice = Join-Path $Dir 'voices\vi_VN-vais1000-medium'
foreach ($ext in '.onnx', '.onnx.json') {
  if (-not (Test-Path "$voice$ext")) { Invoke-WebRequest "$base$ext" -OutFile "$voice$ext" -UseBasicParsing }
}

# The copy for Piper 1.2: the same model, the phoneme map without its multi-letter phonemes.
Copy-Item "$voice.onnx" "$voice-p12.onnx" -Force
$json = [IO.File]::ReadAllText("$voice.onnx.json", [Text.Encoding]::UTF8)
$removed = New-Object Collections.Generic.List[string]
$json = [regex]::Replace($json, '\s*"((?:[^"\\]|\\.)*)": \[\s*(\d+)\s*\],?', {
    param($m)
    $key = [regex]::Unescape($m.Groups[1].Value)
    $letters = @($key.ToCharArray() | Where-Object { -not [char]::IsLowSurrogate($_) }).Count
    if ($letters -gt 1) { $removed.Add($m.Groups[2].Value); return '' }
    return $m.Value
  })
$json = [regex]::Replace($json, ',(\s*\})', '$1')
[IO.File]::WriteAllText("$voice-p12.onnx.json", $json, (New-Object Text.UTF8Encoding $false))
"Piper: $exe"
"Voice: $voice-p12.onnx (left out phoneme ids: $($removed -join ', '))"
