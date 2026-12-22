# Makes the series of narrated guide videos (8 short lessons, each for desktops and for phones):
#   1-3, 7  tool/club_head_guide/club_head_guide_test.dart (account, club and staff, members, belt exams)
#   4-6, 8  tool/tournament_guide/tournament_guide_test.dart (athletes, officials and cards, profiles
#           and results, the account of a unit outside the federation)
# The guides render their lessons with --dart-define=GUIDE_VIDEO=<layout>, then build_lesson.ps1
# speaks and exports each one.
#
#   powershell -ExecutionPolicy Bypass -File tool/guide_video/make_videos.ps1 -Out <absolute folder>
#     [-Layout phone|desktop|both] [-Lessons 1,3] [-FramesOnly] [-AnyVoice]
#
# Writes <Out>\May tinh\Bai NN - ....mp4 and <Out>\Dien thoai\Bai NN - ....mp4 (each with its
# .pptx), and keeps the frames under <Out>\_frames. Windows only (PowerPoint, Windows voices).
# This file stays ASCII.
param(
  [Parameter(Mandatory = $true)][string]$Out,
  [ValidateSet('phone', 'desktop', 'both')][string]$Layout = 'both',
  [int[]]$Lessons = @(),
  [switch]$FramesOnly,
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
    foreach ($dir in Get-ChildItem $frames -Directory | Sort-Object Name) {
      $number = [int]($dir.Name -replace '^Bai (\d+).*$', '$1')
      if ($Lessons.Count -gt 0 -and $Lessons -notcontains $number) { continue }
      $mp4 = Join-Path $Out "$($folders[$l])\$($dir.Name).mp4"
      $build = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'build_lesson.ps1'), '-Dir', $dir.FullName, '-Out', $mp4)
      if ($AnyVoice) { $build += '-AnyVoice' }
      & powershell @build
      if ($LASTEXITCODE -ne 0) { throw "Building $($dir.Name) failed ($l)." }
    }
  }
} finally {
  Pop-Location
}
