# Makes the guide videos for federation clubs, each for desktops and for phones, in this order
# (the videos carry no numbers; the folders under _frames are numbered only to keep the order):
#   1 account and profile, 2 HLV and tro giang accounts, 3 members, 4 belt exams
#       tool/club_head_guide/club_head_guide_test.dart
#   5 tournaments for a federation club (entries from profiles, officials, fee QR, the signed list,
#     cards, results), 6 tournaments for a unit outside the federation (its account, its profiles
#     first, then the same entries)
#       tool/tournament_guide/tournament_guide_test.dart
# The guides render their lessons with --dart-define=GUIDE_VIDEO=<layout>, then build_lesson.ps1
# speaks and exports each one (the Windows voice "Microsoft An", a man, by default; -Engine piper
# for Piper's female voice, after setup_piper.ps1).
#
#   powershell -ExecutionPolicy Bypass -File tool/guide_video/make_videos.ps1 -Out <absolute folder>
#     [-Layout phone|desktop|both] [-Lessons 1,3] [-FramesOnly] [-Engine windows|piper] [-AnyVoice]
#
# Writes <Out>\May tinh\<name>.mp4 and <Out>\Dien thoai\<name>.mp4 (each with its .pptx), and keeps
# the frames under <Out>\_frames. Windows only (PowerPoint). This file stays ASCII.
param(
  [Parameter(Mandatory = $true)][string]$Out,
  [ValidateSet('phone', 'desktop', 'both')][string]$Layout = 'both',
  [int[]]$Lessons = @(),
  [switch]$FramesOnly,
  [ValidateSet('windows', 'piper')][string]$Engine = 'windows',
  [switch]$AnyVoice
)
$ErrorActionPreference = 'Stop'
$Out = [IO.Path]::GetFullPath($Out)
$presentation = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$layouts = if ($Layout -eq 'both') { @('desktop', 'phone') } else { @($Layout) }
$folders = @{ desktop = 'May tinh'; phone = 'Dien thoai' }

Push-Location $presentation
try {
  foreach ($l in $layouts) {
    $frames = Join-Path $Out "_frames\$l"
    $null = New-Item -ItemType Directory -Force $frames
    foreach ($guide in @(
        @('tool/club_head_guide/club_head_guide_test.dart', 'HEAD_GUIDE_OUT'),
        @('tool/tournament_guide/tournament_guide_test.dart', 'TOURNAMENT_GUIDE_OUT'))) {
      "Rendering $($guide[0]) ($l)"
      & flutter test $guide[0] "--dart-define=$($guide[1])=$frames" "--dart-define=GUIDE_VIDEO=$l"
      if ($LASTEXITCODE -ne 0) { throw "$($guide[0]) failed ($l)." }
    }
    if ($FramesOnly) { continue }
    foreach ($dir in Get-ChildItem $frames -Directory | Where-Object { $_.Name -match '^\d+ - ' } | Sort-Object Name) {
      $number = [int]($dir.Name -replace '^(\d+) - .*$', '$1')
      if ($Lessons.Count -gt 0 -and $Lessons -notcontains $number) { continue }
      $name = $dir.Name -replace '^\d+ - ', ''
      $mp4 = Join-Path $Out "$($folders[$l])\$name.mp4"
      $build = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'build_lesson.ps1'),
        '-Dir', $dir.FullName, '-Out', $mp4, '-Engine', $Engine)
      if ($AnyVoice) { $build += '-AnyVoice' }
      & powershell @build
      if ($LASTEXITCODE -ne 0) { throw "Building $($dir.Name) failed ($l)." }
    }
  }
} finally {
  Pop-Location
}
