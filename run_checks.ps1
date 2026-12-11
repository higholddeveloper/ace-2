<#
Честный запуск всех автономных проверок tools\check_*.tscn.

Проверка считается проваленной, если:
  - код выхода Godot не 0;
  - в выводе есть строка «Провалено проверок: N» с N > 0;
  - в выводе есть признаки ошибки (см. $failPattern);
  - проверка не завершилась за $TimeoutSec секунд (по умолчанию 300: check_flight идёт около двух минут).
Предупреждение (не провал): в выводе нет ни одной строки OK.

Запуск из корня проекта:
  powershell -ExecutionPolicy Bypass -File .\run_checks.ps1 -Godot "C:\путь\Godot_v4.7.2-stable_win64_console.exe"
Путь можно один раз задать переменной окружения:  $env:GODOT = "C:\путь\...console.exe"
Показать полный вывод каждой проверки:  добавьте -ShowOutput
Не обновлять кэш Godot перед проверками:  добавьте -SkipImport
Код возврата скрипта: 0 = всё прошло, 1 = есть провалы, 2 = не найден Godot.
#>
param(
    [string]$Godot = $env:GODOT,
    [string]$Root = (Get-Location).Path,
    [int]$TimeoutSec = 300,
    [switch]$ShowOutput,
    [switch]$SkipImport
)

$ErrorActionPreference = 'Continue'

# Признаки провала в выводе (редактируйте под формат своих проверок)
$failPattern = 'ПРОВАЛ|FAIL|SCRIPT ERROR|Parse Error|Failed to load|^\s*ERROR|Ошибки ContentRegistry:\s*\[[^\]]'

if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    Write-Host 'Укажите путь к консольному Godot: -Godot "C:\...\Godot_v4.7.2-stable_win64_console.exe" (или переменная окружения GODOT).' -ForegroundColor Red
    exit 2
}

$Root = (Resolve-Path $Root).Path
$scenes = Get-ChildItem -Path (Join-Path $Root 'tools') -Filter 'check_*.tscn' -ErrorAction SilentlyContinue | Sort-Object Name
if (-not $scenes) {
    Write-Host 'В tools\ не найдено ни одной check_*.tscn.' -ForegroundColor Red
    exit 2
}

# Новые class_name и файлы видны проверкам только после обновления кэша Godot.
if (-not $SkipImport) {
    Write-Host 'Обновление кэша Godot (--import)...' -ForegroundColor DarkGray
    & $Godot --headless --path $Root --import 2>&1 | Out-Null
}

$fixedStep = @('check_ai.tscn', 'check_intercept.tscn', 'check_escort.tscn', 'check_patrol.tscn', 'check_defense.tscn', 'check_training.tscn')

$results = @()

foreach ($s in $scenes) {
    $res = 'res://tools/' + $s.Name
    $outF = [System.IO.Path]::GetTempFileName()
    $errF = [System.IO.Path]::GetTempFileName()
    $godotArgs = @('--headless', '--path', ('"{0}"' -f $Root), $res)
    # Долгие полёты (check_ai, check_intercept, check_escort, check_patrol, check_defense, check_training) идут с фиксированным шагом: секунда полёта считается быстрее секунды на часах.
    if ($fixedStep -contains $s.Name) { $godotArgs = @('--fixed-fps', '60') + $godotArgs }

    $p = Start-Process -FilePath $Godot -ArgumentList $godotArgs -NoNewWindow `
        -RedirectStandardOutput $outF -RedirectStandardError $errF -PassThru
    $null = $p.Handle   # чтобы код выхода гарантированно сохранился

    $timedOut = $false
    $code = $null
    if (-not $p.WaitForExit($TimeoutSec * 1000)) {
        $timedOut = $true
        try { $p.Kill() } catch { }
    } else {
        $code = $p.ExitCode
    }

    $o = Get-Content -LiteralPath $outF -Encoding UTF8 -Raw
    $e = Get-Content -LiteralPath $errF -Encoding UTF8 -Raw
    Remove-Item -LiteralPath $outF, $errF -ErrorAction SilentlyContinue
    $out = (@($o, $e) | Where-Object { $_ }) -join "`n"

    $reasons = @()
    if ($timedOut) { $reasons += "нет завершения за $TimeoutSec с" }
    elseif ($code -ne 0) { $reasons += "код выхода $code" }

    if ($out -match 'Провалено проверок:\s*(\d+)') {
        if ([int]$Matches[1] -gt 0) { $reasons += ("провалено проверок: " + $Matches[1]) }
    }

    $badLines = @($out -split "`r?`n" |
        Where-Object { $_ -notmatch 'Провалено проверок:\s*0' -and $_ -match $failPattern })
    if ($badLines.Count -gt 0) { $reasons += ("строк с ошибкой: " + $badLines.Count) }

    $okCount = ([regex]::Matches($out, '(?m)\bOK\b')).Count
    $note = ''
    if ($reasons.Count -eq 0 -and $okCount -eq 0) { $note = 'нет строк OK, проверка может быть пустой' }

    $status = if ($reasons.Count -gt 0) { 'FAIL' } elseif ($note) { 'WARN' } else { 'OK' }

    $results += [pscustomobject]@{
        Check  = $s.BaseName
        Status = $status
        Code   = if ($timedOut) { 'timeout' } else { $code }
        OK     = $okCount
        Note   = ((@($reasons) + $note) | Where-Object { $_ }) -join '; '
    }

    if ($status -eq 'FAIL' -and $badLines.Count -gt 0) {
        Write-Host ("[{0}] первые строки с ошибкой:" -f $s.BaseName) -ForegroundColor Red
        $badLines | Select-Object -First 5 | ForEach-Object { Write-Host ("   " + $_.Trim()) -ForegroundColor Red }
    }
    if ($ShowOutput) {
        Write-Host ("----- {0} -----" -f $s.BaseName) -ForegroundColor Cyan
        Write-Host $out
    }
}

Write-Host ''
$results | Format-Table -AutoSize

$failed = @($results | Where-Object { $_.Status -eq 'FAIL' })
if ($failed.Count -gt 0) {
    Write-Host ("Провалено проверок: {0} из {1}" -f $failed.Count, $results.Count) -ForegroundColor Red
    exit 1
}
Write-Host ("Все проверки пройдены: {0}" -f $results.Count) -ForegroundColor Green
exit 0
