# Renders the first page of a PDF to a PNG with the Windows PDF renderer (WinRT Windows.Data.Pdf).
# club_head_guide_test.dart calls it for the pages that show a document the site makes: the
# preview window of the site shows PDFs in the browser, which a widget test does not have.
#   powershell -NoProfile -ExecutionPolicy Bypass -File render_pdf_page.ps1 -Pdf <in.pdf> -Png <out.png> [-Width 1240]
param([string]$Pdf, [string]$Png, [int]$Width = 1240)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$methods = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 }
$asTask = ($methods | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
$asAction = ($methods | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' })[0]
function Wait-Operation($op, [type]$type) { $task = $asTask.MakeGenericMethod($type).Invoke($null, @($op)); $task.Wait(); $task.Result }
function Wait-Action($op) { $task = $asAction.Invoke($null, @($op)); $task.Wait() }
[void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
[void][Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
[void][Windows.Graphics.Imaging.BitmapEncoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
[void][Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
$file = Wait-Operation ([Windows.Storage.StorageFile]::GetFileFromPathAsync((Resolve-Path $Pdf).Path)) ([Windows.Storage.StorageFile])
$doc = Wait-Operation ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($file)) ([Windows.Data.Pdf.PdfDocument])
$page = $doc.GetPage(0)
$options = New-Object Windows.Data.Pdf.PdfPageRenderOptions
$options.DestinationWidth = $Width
$options.DestinationHeight = [uint32]($Width * $page.Size.Height / $page.Size.Width)
$options.BitmapEncoderId = [Windows.Graphics.Imaging.BitmapEncoder]::PngEncoderId
$stream = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
Wait-Action ($page.RenderToStreamAsync($stream, $options))
$read = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($stream.GetInputStreamAt(0))
$out = [System.IO.File]::Create($Png)
$read.CopyTo($out)
$out.Close()
