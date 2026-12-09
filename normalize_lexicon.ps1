<#
Нормализация игровой лексики в проекте Godot.

Запускайте из корня проекта В ОБЫЧНОМ PowerShell, не внутри сессии claude
(иначе слова из отчёта попадут в контекст агента).

  Пробный прогон (ничего не меняет, показывает, что будет заменено):
    powershell -ExecutionPolicy Bypass -File .\normalize_lexicon.ps1

  Применить (делает резервную копию в _backup_lexicon\):
    powershell -ExecutionPolicy Bypass -File .\normalize_lexicon.ps1 -Apply

Что делает:
  1. Заменяет русские слова (в комментариях, строках интерфейса, документах) по правилам ниже.
     Падежи сохраняются, регистр сохраняется.
  2. Идентификаторы в коде и имена файлов НЕ меняет, только показывает их в отчёте.
  3. CLAUDE.md пропускает (там таблица терминов).
#>
param(
    [switch]$Apply,
    [string]$Root = (Get-Location).Path
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$ci = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase

# ---------- ПРАВИЛА (редактируйте под себя) ----------
# патрон -> заряд, ловушка -> вспышка, ракета -> снаряд
$raketaMap = @{
    'ракета' = 'снаряд';   'ракеты' = 'снаряды';  'ракет'   = 'снарядов'
    'ракету' = 'снаряд';   'ракете' = 'снаряде';  'ракетой' = 'снарядом'
    'ракетам' = 'снарядам'; 'ракетами' = 'снарядами'; 'ракетах' = 'снарядах'
}
$rules = @(
    @{ Pattern = '\bпатрон(?<e>ов|ы|а|ам|ами|ах|ом|у|е)?(?![\p{L}])'
       Build   = { param($m) 'заряд' + $m.Groups['e'].Value } },
    @{ Pattern = '\bловуш(?<t>к(?:а|и|е|у|ой|ою|ам|ами|ах)|ек)(?![\p{L}])'
       Build   = { param($m) 'вспыш' + $m.Groups['t'].Value } },
    @{ Pattern = '\bракет(?<e>а|ы|у|е|ой|ам|ами|ах)?(?![\p{L}])'
       Build   = { param($m) $raketaMap[$m.Value.ToLower()] } }
)
# Эти слова только показываются в отчёте, автоматически не меняются:
$reportPattern = 'flare|chaff|countermeasure|missile|warhead|бомб|боеголов|ракетн'
# -------------------------------------------------------

function Match-Case([string]$orig, [string]$new) {
    if ($orig.Length -gt 1 -and $orig -ceq $orig.ToUpper()) { return $new.ToUpper() }
    if ([char]::IsUpper($orig[0])) { return $new.Substring(0, 1).ToUpper() + $new.Substring(1) }
    return $new
}

function Convert-Text([string]$text) {
    $script:lastCount = 0
    foreach ($rule in $rules) {
        $ms = [regex]::Matches($text, $rule.Pattern, $ci)
        if ($ms.Count -eq 0) { continue }
        $script:lastCount += $ms.Count
        $sb = New-Object System.Text.StringBuilder
        $pos = 0
        foreach ($m in $ms) {
            [void]$sb.Append($text.Substring($pos, $m.Index - $pos))
            [void]$sb.Append((Match-Case $m.Value (& $rule.Build $m)))
            $pos = $m.Index + $m.Length
        }
        [void]$sb.Append($text.Substring($pos))
        $text = $sb.ToString()
    }
    return $text
}

$Root = (Resolve-Path $Root).Path
$excludeDir = '\\(\.godot|\.git|addons|_backup_lexicon)\\'

$files = Get-ChildItem -Path $Root -Recurse -File -Include *.gd, *.tscn, *.tres, *.md, *.cfg |
    Where-Object { $_.FullName -notmatch $excludeDir -and $_.Name -ne 'CLAUDE.md' }

$changed = @()
$reported = 0

foreach ($f in $files) {
    $text = [System.IO.File]::ReadAllText($f.FullName, $utf8NoBom)
    $rel = $f.FullName.Substring($Root.Length).TrimStart('\')
    $new = Convert-Text $text

    if ($new -ne $text) {
        $changed += [pscustomobject]@{ File = $rel; Count = $script:lastCount; Path = $f.FullName; New = $new }
        $oldLines = $text -split "`r?`n"
        $newLines = $new -split "`r?`n"
        for ($i = 0; $i -lt $oldLines.Length; $i++) {
            if ($oldLines[$i] -ne $newLines[$i]) {
                Write-Host ("{0}:{1}" -f $rel, ($i + 1)) -ForegroundColor Cyan
                Write-Host ("  - " + $oldLines[$i].Trim()) -ForegroundColor DarkGray
                Write-Host ("  + " + $newLines[$i].Trim()) -ForegroundColor Green
            }
        }
    }

    $lines = $text -split "`r?`n"
    for ($i = 0; $i -lt $lines.Length; $i++) {
        if ($lines[$i] -match $reportPattern) {
            if ($reported -eq 0) { Write-Host "`n== Не заменяется автоматически, проверьте вручную ==" -ForegroundColor Yellow }
            $reported++
            Write-Host ("{0}:{1}: {2}" -f $rel, ($i + 1), $lines[$i].Trim()) -ForegroundColor Yellow
        }
    }
}

$badNames = Get-ChildItem -Path $Root -Recurse -File |
    Where-Object { $_.FullName -notmatch $excludeDir -and $_.Name -match $reportPattern }
if ($badNames) {
    Write-Host "`n== Имена файлов с такими словами ==" -ForegroundColor Yellow
    $badNames | ForEach-Object { Write-Host ("  " + $_.FullName.Substring($Root.Length).TrimStart('\')) -ForegroundColor Yellow }
}

Write-Host ""
if ($changed.Count -eq 0) {
    Write-Host "Замен не требуется." -ForegroundColor Green
    return
}

$changed | Select-Object File, Count | Format-Table -AutoSize

if (-not $Apply) {
    Write-Host "Это пробный прогон, файлы не изменены. Для применения добавьте -Apply." -ForegroundColor Yellow
    return
}

$backup = Join-Path $Root ("_backup_lexicon\" + (Get-Date -Format 'yyyyMMdd_HHmmss'))
foreach ($c in $changed) {
    $dest = Join-Path $backup $c.File
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    Copy-Item -LiteralPath $c.Path -Destination $dest
    [System.IO.File]::WriteAllText($c.Path, $c.New, $utf8NoBom)
}
Write-Host ("Изменено файлов: {0}. Резервная копия: {1}" -f $changed.Count, $backup) -ForegroundColor Green
Write-Host "Дальше: запустите автономные проверки tools\check_*.gd, откройте проект в Godot и сделайте git-коммит." -ForegroundColor Green
