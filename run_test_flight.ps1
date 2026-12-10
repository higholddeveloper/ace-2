<#
Запуск песочницы полёта sandbox\test_flight с обновлением кэша Godot.

Новые скрипты с class_name Godot видит только после --import (или после открытия проекта
в редакторе). Без этого запуск из консоли падает с «Could not find type ...».

Запуск из корня проекта:
  powershell -ExecutionPolicy Bypass -File .\run_test_flight.ps1 -Godot "C:\путь\Godot_v4.7.2-stable_win64_console.exe"
Путь можно один раз задать переменной окружения:  $env:GODOT = "C:\путь\...console.exe"
Пропустить обновление кэша:  добавьте -SkipImport
#>
param(
    [string]$Godot = $env:GODOT,
    [string]$Root = (Get-Location).Path,
    [string]$Scene = 'res://sandbox/test_flight/test_flight.tscn',
    [switch]$SkipImport
)

if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    Write-Host 'Укажите путь к консольному Godot: -Godot "C:\...\Godot_v4.7.2-stable_win64_console.exe" (или переменная окружения GODOT).' -ForegroundColor Red
    exit 2
}

if (-not $SkipImport) {
    Write-Host 'Обновление кэша Godot (--import)...' -ForegroundColor DarkGray
    & $Godot --headless --path $Root --import 2>&1 | Out-Null
}

& $Godot --path $Root $Scene
exit $LASTEXITCODE
