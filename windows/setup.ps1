# How a Windows PC looks and works: the tools of packages.json, the settings of settings.reg, and
# the files beside this one where their programs read them. Like the Macs, not which apps it has:
# games, chat and other everyday apps are installed by hand. In an administrator PowerShell, as
# often as you like; it sets everything up again and compares nothing:
#   .\setup.ps1
# What it leaves behind (the profiles, the mac-keys shortcut) names this directory: keep it.
#
# By hand, since Windows or the app lets no script do it:
# - PowerShell 7, from a desktop session: winget install Microsoft.PowerShell. winget has it only as
#   an MSIX, which does not install over ssh (0x80073D19)
# - Taskbar Widgets off: Settings > Personalization > Taskbar (Windows protects TaskbarDa)
# - Windhawk mods: install each one windhawk/mods names from Windhawk's Explore tab; this sets them
#   as the file says once they are there
# - oled.ps1, for an OLED monitor
#
# Over ssh there is no desktop, so a program the person is to see starts in their logon session
# through a task (Start-AsUser).
#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

if ($PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
    if (-not (Test-Path -LiteralPath $pwsh)) { throw 'PowerShell 7 is missing: run winget install Microsoft.PowerShell on the desktop, then this again' }
    & $pwsh -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath
    exit $LASTEXITCODE
}

function Update-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Start-AsUser([string]$Exe, [string]$Arguments) {
    $name = "setup-start-$([IO.Path]::GetFileNameWithoutExtension($Exe))"
    $action = if ($Arguments) { New-ScheduledTaskAction -Execute $Exe -Argument $Arguments } else { New-ScheduledTaskAction -Execute $Exe }
    # Not $env:USERDOMAIN: over ssh it is WORKGROUP, which names no account
    $principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive
    # A task's program is stopped after 72 hours unless told otherwise
    $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $name -TaskPath '\setup-start\' -Force -Action $action -Principal $principal -Settings $settings | Out-Null
    Start-ScheduledTask -TaskName $name -TaskPath '\setup-start\'
    Start-Sleep 2
    Unregister-ScheduledTask -TaskName $name -TaskPath '\setup-start\' -Confirm:$false
}

function Copy-Tree([string]$From, [string]$To) {
    New-Item -ItemType Directory -Force $To | Out-Null
    Copy-Item -Path "$From\*" -Destination $To -Recurse -Force
}

function Find-First([string[]]$Paths) { $Paths | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1 }

# --- apps

# An installed package is left as it is (--ignore-versions: whatever version it has)
winget import -i "$PSScriptRoot\packages.json" --ignore-versions --accept-package-agreements --accept-source-agreements --disable-interactivity
if ($LASTEXITCODE) { throw "winget import exited with $LASTEXITCODE" }
Update-Path
Get-AppxPackage Microsoft.Copilot | Remove-AppxPackage
'✓ apps'

# --- settings

# reg import says only that something failed, and Windows keeps scripts from writing some values
# (the taskbar's search box, Bing in search: Access denied, even to the value they have). So each
# value is read back, and what differs is told
reg.exe import "$PSScriptRoot\settings.reg" 2>&1 | Out-Null
$key = $null
$off = foreach ($l in Get-Content -LiteralPath "$PSScriptRoot\settings.reg") {
    if ($l -match '^\[(.+)\]$') { $key = $Matches[1]; continue }
    if ($l -notmatch '^(?:@|"(?<name>[^"]+)")=(?:dword:(?<dword>[0-9a-f]{8})|"(?<text>.*)")$') { continue }
    $name = $Matches['name']
    $want = if ($Matches['dword']) { [Convert]::ToUInt32($Matches['dword'], 16) } else { $Matches['text'] -replace '\\(.)', '$1' }
    $k = Get-Item -LiteralPath "Registry::$key" -ErrorAction SilentlyContinue
    $have = if ($k) { $k.GetValue($name) }
    if ($null -eq $have -or "$have" -ne "$want") { "$key\$name" }
}
if ($off) { "! not as settings.reg says, set them in Settings: $($off -join ', ')" } else { '✓ settings.reg' }

# --- the shell: the prompt's Nerd Font, icons in ls, and both $PROFILEs loading powershell/profile.ps1

# The font oh-my-posh calls CascadiaCode installs as the family CaskaydiaCove NF
$fonts = 'HKCU:', 'HKLM:' | ForEach-Object {
    $k = Get-Item "$_\Software\Microsoft\Windows NT\CurrentVersion\Fonts" -ErrorAction SilentlyContinue
    if ($k) { $k.GetValueNames() }
}
if (-not ($fonts -like 'CaskaydiaCove NF Regular*')) {
    oh-my-posh font install CascadiaCode --headless
    if ($LASTEXITCODE) { throw "oh-my-posh font install exited with $LASTEXITCODE" }
}
if (-not (Get-Module -ListAvailable Terminal-Icons)) { Install-Module Terminal-Icons -Scope CurrentUser -Force }

$stub = ". '$PSScriptRoot\powershell\profile.ps1'"
foreach ($dir in 'PowerShell', 'WindowsPowerShell') {
    $p = "$([Environment]::GetFolderPath('MyDocuments'))\$dir\Microsoft.PowerShell_profile.ps1"
    $now = if (Test-Path -LiteralPath $p) { (Get-Content -LiteralPath $p -Raw).Trim() } else { '' }
    if ($now -and $now -ne $stub) { Copy-Item -LiteralPath $p "$p.$(Get-Date -Format yyyyMMddHHmmss).bak" }
    New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null
    Set-Content -LiteralPath $p -Value $stub -Encoding utf8
}
'✓ shell'

# --- Windows Terminal: the keys of terminal/appearance.json merged into its settings; every other
# key stays as it is

$terminal = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
$want = Get-Content -LiteralPath "$PSScriptRoot\terminal\appearance.json" -Raw | ConvertFrom-Json -AsHashtable
# Terminal never opened: it fills in the rest
$json = (& { if (Test-Path -LiteralPath $terminal) { Get-Content -LiteralPath $terminal -Raw } else { '{}' } }) | ConvertFrom-Json -AsHashtable -Depth 64
# Top-level settings (defaultProfile is PowerShell 7, whose GUID is the same on every machine)
foreach ($k in $want.global.Keys) { $json[$k] = $want.global[$k] }
# A color scheme is added, or replaces the one with its name
$json.schemes = @(@($json.schemes | Where-Object { $_ -and $_.name -notin $want.schemes.name }) + $want.schemes)
if (-not $json.profiles) { $json.profiles = [ordered]@{} }
if (-not $json.profiles.defaults) { $json.profiles.defaults = [ordered]@{} }
foreach ($k in $want.defaults.Keys) { $json.profiles.defaults[$k] = $want.defaults[$k] }
# A profile by name, once Terminal lists it (Ubuntu, after WSL); null drops the override
foreach ($name in $want.profiles.Keys) {
    foreach ($p in @($json.profiles.list | Where-Object { $_.name -eq $name })) {
        foreach ($k in $want.profiles[$name].Keys) {
            if ($null -eq $want.profiles[$name][$k]) { $p.Remove($k) } else { $p[$k] = $want.profiles[$name][$k] }
        }
    }
}
New-Item -ItemType Directory -Force (Split-Path $terminal) | Out-Null
Set-Content -LiteralPath $terminal -Value ($json | ConvertTo-Json -Depth 64) -Encoding utf8
'✓ Windows Terminal'

# --- mac-keys.ahk: at login (a shortcut in Startup) and running now

$ahk = Find-First "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe", "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe"
if (-not $ahk) { throw 'AutoHotkey64.exe is not installed' }
$keys = "`"$PSScriptRoot\mac-keys.ahk`""
$l = (New-Object -ComObject WScript.Shell).CreateShortcut("$([Environment]::GetFolderPath('Startup'))\mac-keys.lnk")
$l.TargetPath = $ahk
$l.Arguments = $keys
$l.Save()
# #SingleInstance holds per path: one started from another copy would send every key twice
Get-CimInstance Win32_Process -Filter "Name like 'AutoHotkey%'" | Where-Object { $_.CommandLine -like '*mac-keys.ahk*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Start-AsUser $ahk $keys
'✓ mac-keys'

# --- YASB reloads when its files change

Copy-Tree "$PSScriptRoot\yasb" "$HOME\.config\yasb"
'✓ YASB'

# --- PowerToys, which writes its settings when it quits, over what was copied while it ran

$powertoys = Find-First "$env:LOCALAPPDATA\PowerToys\PowerToys.exe", "$env:ProgramFiles\PowerToys\PowerToys.exe"
Get-Process PowerToys* -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 2
Copy-Tree "$PSScriptRoot\powertoys\settings" "$env:LOCALAPPDATA\Microsoft\PowerToys"
if ($powertoys) { Start-AsUser $powertoys }
'✓ PowerToys'

# Command Palette on Alt+Space (Win+Alt+Space by default), where Spotlight is on a Mac. It writes its
# settings when it first runs, which PowerToys starts
$palette = "$env:LOCALAPPDATA\Packages\Microsoft.CommandPalette_8wekyb3d8bbwe\LocalState\settings.json"
for ($i = 0; $i -lt 60 -and -not (Test-Path -LiteralPath $palette); $i++) { Start-Sleep 1 }
if (Test-Path -LiteralPath $palette) {
    $running = @(Get-Process Microsoft.CmdPal.UI -ErrorAction SilentlyContinue)
    $exe = if ($running) { $running[0].Path }
    $running | Stop-Process -Force
    Start-Sleep 1
    [IO.File]::WriteAllText($palette, ((Get-Content -LiteralPath $palette -Raw) -replace '(?s)("Hotkey":\s*\{\s*"win":\s*)(true|false)', '${1}false'))
    if ($exe) { Start-AsUser $exe }
    '✓ Command Palette on Alt+Space'
} else { '! Command Palette has not run: log in, and run this again' }

# --- Windhawk: kept out of the network and ssh daemons, and each installed mod of
# windhawk/mods/<id>.json has its settings

# Its engine goes into every process, and a mod's settings changing crashed the Go programs it was
# in (tailscaled and sing-box, 0xc0000005): the PC fell off the network. The mods only change what
# a person sees. The engine reads this when Windhawk starts; restarting it unloads the engine from
# every process, which crashes tailscaled once more (its service starts it again)
$engine = 'HKLM:\SOFTWARE\Windhawk\Engine\Settings'
$exclude = 'tailscaled.exe|tailscale-ipn.exe|sshd.exe|sing-box.exe'
if ((Test-Path -LiteralPath $engine) -and (Get-Item -LiteralPath $engine).GetValue('Exclude') -ne $exclude) {
    Set-ItemProperty $engine Exclude $exclude
    Restart-Service Windhawk
    '✓ Windhawk kept out of the network and ssh daemons'
}

foreach ($f in Get-ChildItem -LiteralPath "$PSScriptRoot\windhawk\mods" -Filter *.json) {
    $key = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$($f.BaseName)"
    if (-not (Test-Path -LiteralPath $key)) { "! install $($f.BaseName) from Windhawk's Explore tab, and run this again"; continue }
    $m = Get-Content -LiteralPath $f.FullName -Raw | ConvertFrom-Json
    # -Force on a key that exists empties it: a setting the file drops goes
    New-Item "$key\Settings" -Force | Out-Null
    foreach ($p in $m.settings.PSObject.Properties) {
        New-ItemProperty "$key\Settings" $p.Name -PropertyType $p.Value.type -Value $p.Value.value | Out-Null
    }
    Set-ItemProperty $key Disabled ([int][bool]$m.disabled) -Type DWord
    # A running mod reloads its settings when this changes
    Set-ItemProperty $key SettingsChangeTime ([int][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) -Type DWord
    "✓ Windhawk $($f.BaseName)"
}

# --- Explorer reads settings.reg's Explorer settings when it starts. Nobody logged in: it reads
# them when someone does

if (Get-Process explorer -ErrorAction SilentlyContinue) {
    Get-Process explorer | Stop-Process -Force
    # Winlogon starts the shell again in the person's session; one started from here would be in ssh's
    for ($i = 0; $i -lt 15 -and -not (Get-Process explorer -ErrorAction SilentlyContinue); $i++) { Start-Sleep 1 }
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-AsUser "$env:SystemRoot\explorer.exe" }
    '✓ Explorer restarted'
}
