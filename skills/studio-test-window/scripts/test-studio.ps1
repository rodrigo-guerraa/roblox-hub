# Opens, guards and closes a Studio window of the agent's own (guide: ../SKILL.md). It never touches another window.
#   test-studio.ps1 check                        free memory, heavy jobs, display
#   test-studio.ps1 open  -Place <file.rbxl>     prints the new window's process id
#   test-studio.ps1 guard -Place <file.rbxl> -Id <pid>   run in the background: closes that window if memory runs out
#   test-studio.ps1 close -Place <file.rbxl> -Id <pid>
param(
	[Parameter(Mandatory)][ValidateSet("check", "open", "guard", "close")][string]$Action,
	[string]$Place,
	[int]$Id,
	[int]$MinFreeMB = 2500,
	[int]$MinCommitMB = 4500
)
$ErrorActionPreference = "Stop"

function Get-FreeMemory {
	$os = Get-CimInstance Win32_OperatingSystem
	[pscustomobject]@{ Ram = [int]($os.FreePhysicalMemory / 1024); Commit = [int]($os.FreeVirtualMemory / 1024) }
}

# the process, only while it still shows the test place
function Get-OwnWindow {
	if (-not $Place -or -not $Id) { throw "give -Place and -Id" }
	$name = Split-Path $Place -Leaf
	Get-Process -Id $Id -ErrorAction SilentlyContinue |
		Where-Object { $_.ProcessName -eq "RobloxStudioBeta" -and $_.MainWindowTitle -like "*$name*" }
}

function Get-StudioPath {
	$running = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue | Select-Object -First 1
	if ($running) { return $running.Path }
	# the registry can still name an old version, so the newest folder on disk it is
	$found = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\version-*\RobloxStudioBeta.exe" -ErrorAction SilentlyContinue |
		Sort-Object LastWriteTime -Descending | Select-Object -First 1
	if (-not $found) { throw "Roblox Studio was not found" }
	$found.FullName
}

switch ($Action) {
	"check" {
		$free = Get-FreeMemory
		"free RAM $($free.Ram) MB (wanted $MinFreeMB), free commit $($free.Commit) MB (wanted $MinCommitMB)"
		$jobs = @(Get-Process ffmpeg, blender -ErrorAction SilentlyContinue)
		"rendering jobs running: $($jobs.Count)"
		Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue |
			ForEach-Object { "Studio $($_.Id): $([int]($_.PrivateMemorySize64 / 1MB)) MB, $($_.MainWindowTitle)" }
	}
	"open" {
		$file = (Resolve-Path $Place).Path
		$free = Get-FreeMemory
		if ($free.Ram -lt $MinFreeMB -or $free.Commit -lt $MinCommitMB) {
			"NOT OPENED: free RAM $($free.Ram) MB, free commit $($free.Commit) MB"
			exit 1
		}
		$before = @(Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue | ForEach-Object Id)
		Start-Process (Get-StudioPath) -ArgumentList "`"$file`""
		$name = Split-Path $file -Leaf
		$deadline = (Get-Date).AddSeconds(60)
		do {
			Start-Sleep 2
			$own = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue |
				Where-Object { $_.Id -notin $before -and $_.MainWindowTitle -like "*$name*" } | Select-Object -First 1
		} until ($own -or (Get-Date) -gt $deadline)
		if (-not $own) { "NOT FOUND: no new window shows $name after 60 s"; exit 1 }
		"OPENED $($own.Id)"
	}
	"guard" {
		$low = 0
		while ($own = Get-OwnWindow) {
			$free = Get-FreeMemory
			if ($free.Ram -lt 450 -or $free.Commit -lt 1200) { $low++ } else { $low = 0 }
			if ($low -ge 3) {
				$own.Kill()
				"GUARD closed the test window: free RAM $($free.Ram) MB, free commit $($free.Commit) MB"
				exit 1
			}
			Start-Sleep 3
		}
		"the test window is closed"
	}
	"close" {
		$own = Get-OwnWindow
		if (-not $own) { "process $Id does not show that place: nothing closed"; exit 1 }
		$own.Kill()
		$own.WaitForExit()
		"CLOSED $Id"
	}
}
