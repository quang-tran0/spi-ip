# Build the SPI spec PDF -> doc/spec/specification.pdf
#   (intermediate files go to doc/spec/build/, which is git-ignored)
#   .\build.ps1          build
#   .\build.ps1 -Open    build and open the PDF
#   .\build.ps1 -Clean   remove the build directory
param([switch]$Open, [switch]$Clean)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$out = Join-Path $PSScriptRoot 'build'
$pdf = Join-Path $out 'main.pdf'

if ($Clean) { if (Test-Path $out) { Remove-Item -Recurse -Force $out }; Write-Host 'Cleaned.'; exit 0 }
New-Item -ItemType Directory -Force $out | Out-Null

$pdflatexArgs = @('-interaction=nonstopmode', '-halt-on-error', '-file-line-error', "-output-directory=$out", 'main.tex')

if (Get-Command pdflatex -ErrorAction SilentlyContinue) {
    # Rerun (max 4 passes) until the table of contents and cross references settle.
    foreach ($pass in 1..4) {
        Write-Host "pdflatex pass $pass ..."
        & pdflatex @pdflatexArgs | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Build FAILED. Errors from build\main.log:" -ForegroundColor Red
            Select-String -Path (Join-Path $out 'main.log') -Pattern '^(\S+:\d+:|!)' -Context 0,2 | Select-Object -First 10
            exit 1
        }
        if ($pass -ge 2 -and -not (Select-String -Path (Join-Path $out 'main.log') -Pattern 'Rerun to get' -Quiet)) { break }
    }
    $warn = Select-String -Path (Join-Path $out 'main.log') -Pattern 'LaTeX Warning|Overfull'
    if ($warn) { Write-Host 'Warnings:' -ForegroundColor Yellow; $warn | ForEach-Object { '  ' + $_.Line } }
}
elseif (Get-Command docker -ErrorAction SilentlyContinue) {
    Write-Host 'pdflatex not found, building with Docker image texlive/texlive (large first download) ...'
    foreach ($pass in 1..2) {
        docker run --rm -v "${PSScriptRoot}:/doc" -w /doc texlive/texlive `
            pdflatex -interaction=nonstopmode -halt-on-error -file-line-error -output-directory=build main.tex | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Host 'Build FAILED, see build\main.log' -ForegroundColor Red; exit 1 }
    }
}
else {
    Write-Host 'No LaTeX found. Install MiKTeX:  winget install MiKTeX.MiKTeX' -ForegroundColor Yellow
    exit 1
}

# Publish the final PDF next to the sources (tracked by git; build/ is ignored).
$final = Join-Path $PSScriptRoot 'specification.pdf'
Copy-Item $pdf $final -Force
Write-Host "OK -> $final" -ForegroundColor Green
if ($Open) { Invoke-Item $final }
