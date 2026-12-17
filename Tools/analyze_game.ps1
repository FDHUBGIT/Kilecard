param(
	[string]$GodotConsolePath = ""
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$sceneDirectory = Join-Path $projectRoot "Scenes"
$assetsDirectory = Join-Path $projectRoot "Assets"
$statePath = Join-Path $PSScriptRoot "analysis_state.json"
$changelogPath = Join-Path $sceneDirectory "generated_changelog.txt"
$changelogScenePath = Join-Path $sceneDirectory "ChangeLog.tscn"
$exePath = Join-Path $projectRoot "jump-card.exe"
$consoleExePath = Join-Path $projectRoot "jump-card.console.exe"

if ([string]::IsNullOrWhiteSpace($GodotConsolePath)) {
	$metadataPath = Join-Path $projectRoot ".godot\editor\project_metadata.cfg"
	if (Test-Path -LiteralPath $metadataPath) {
		$metadataText = [System.IO.File]::ReadAllText($metadataPath)
		$editorMatch = [regex]::Match($metadataText, 'executable_path="([^"]+)"')
		if ($editorMatch.Success) {
			$editorPath = $editorMatch.Groups[1].Value.Replace("/", "\")
			$consoleName = [System.IO.Path]::GetFileNameWithoutExtension($editorPath) + "_console.exe"
			$GodotConsolePath = Join-Path (Split-Path -Parent $editorPath) $consoleName
		}
	}
}

if (-not (Test-Path -LiteralPath $GodotConsolePath)) {
	$godotCommand = Get-Command "godot_console.exe" -ErrorAction SilentlyContinue
	if ($null -ne $godotCommand) {
		$GodotConsolePath = $godotCommand.Source
	}
}
if (-not (Test-Path -LiteralPath $GodotConsolePath)) {
	throw "Godot console executable not found. Pass its path with -GodotConsolePath."
}

$trackedFiles = @()
$trackedFiles += Get-ChildItem -LiteralPath $sceneDirectory -File -Recurse |
	Where-Object { $_.Extension -in @(".gd", ".tscn") -and $_.Name -notin @("ChangeLog.tscn", "change_log.gd") }
$trackedFiles += Get-ChildItem -LiteralPath $assetsDirectory -File -Recurse |
	Where-Object { $_.Extension -notin @(".import", ".uid") }
$trackedFiles += Get-Item -LiteralPath (Join-Path $projectRoot "project.godot")

$currentHashes = @{}
foreach ($file in $trackedFiles) {
	$relativePath = $file.FullName.Substring($projectRoot.Length + 1).Replace("\", "/")
	$currentHashes[$relativePath] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
}

$hasBaseline = Test-Path -LiteralPath $statePath
$previousHashes = @{}
if ($hasBaseline) {
	$previousState = [System.IO.File]::ReadAllText($statePath) | ConvertFrom-Json
	if ($null -eq $previousState.files) {
		throw "The analysis baseline is invalid: $statePath"
	}
	foreach ($property in $previousState.files.PSObject.Properties) {
		$previousHashes[$property.Name] = [string]$property.Value
	}
}

$changedPaths = @()
if ($hasBaseline) {
	foreach ($path in $currentHashes.Keys) {
		if (-not $previousHashes.ContainsKey($path) -or $previousHashes[$path] -ne $currentHashes[$path]) {
			$changedPaths += $path
		}
	}
	foreach ($path in $previousHashes.Keys) {
		if (-not $currentHashes.ContainsKey($path)) {
			$changedPaths += $path
		}
	}
}

$smokeLog = Join-Path $env:TEMP ("kilecard-smoke-{0}.log" -f $PID)
Write-Output "Running project gameplay checks..."
& $GodotConsolePath --headless --path $projectRoot --script "res://Tests/game_smoke_test.gd" *> $smokeLog
$smokeExitCode = $LASTEXITCODE
$smokeOutput = [System.IO.File]::ReadAllText($smokeLog)
if ($smokeExitCode -ne 0 -or $smokeOutput -notmatch "All smoke tests passed\.") {
	Write-Output $smokeOutput
	throw "Gameplay smoke tests failed. See $smokeLog"
}
Write-Output $smokeOutput

$previousChangelog = [System.IO.File]::ReadAllText($changelogPath)
$changelogWasUpdated = $false
$currentVersion = "0.0.4.0"
if ($previousChangelog -match '(?m)^KileCard(?: update | - Aggiornamento )(\d+\.\d+\.\d+\.\d+|\d+\.\d+\.\d+)$') {
	$currentVersion = $Matches[1]
}

$newChangelog = $previousChangelog
if ($changedPaths.Count -gt 0) {
	$messages = @()
	foreach ($path in $changedPaths) {
		$message = switch -Regex ($path) {
			"^Scenes/character_scene\.(gd|tscn)$" { "I controlli touch si attivano su smartphone. ACTION compare vicino al negozio e serve solo ad aprirlo."; break }
			"^Scenes/(PreviousChangeLog\.tscn|previous_change_log\.gd)$" { "Aggiunto l'archivio dei changelog precedenti, consultabile fino alla versione 0.0.2."; break }
			"^Scenes/shop\.gd$" { "ACTION compare vicino al negozio e serve solo ad aprirlo."; break }
			"^Scenes/Level\d+\.tscn$" { "Aggiornati i livelli."; break }
			"^Scenes/(enemy|enemy\.tscn)" { "Corretto lo scontro con i funghi: saltandoci sopra li sconfiggi correttamente."; break }
			"^Scenes/(collectable|collectable\.tscn)" { "Aggiornati gli oggetti da raccogliere."; break }
			"^Scenes/piattaforma_temporanea" { "Aggiornate le piattaforme temporanee."; break }
			"^Scenes/(finish|fall_area)" { "Aggiornate le uscite e le zone pericolose."; break }
			"^Scenes/(main_menu|Levels|levels)\." { "Aggiornati i menu e la selezione dei livelli."; break }
			"^Scenes/" { "Aggiornati alcuni elementi del gioco."; break }
			"^Assets/" { "Aggiornati gli elementi grafici o sonori."; break }
			"^project\.godot$" { "Aggiornate le impostazioni del gioco."; break }
			default { "Aggiornato il gioco."; break }
		}
		if ($messages -notcontains $message) {
			$messages += $message
		}
	}

	$versionParts = $currentVersion.Split(".")
	if ($versionParts.Length -eq 3) {
		$nextVersion = "0.0.4.{0}" -f ([int]$versionParts[2] + 1)
	} else {
		$nextVersion = "{0}.{1}.{2}.{3}" -f $versionParts[0], $versionParts[1], $versionParts[2], ([int]$versionParts[3] + 1)
	}
	$newChangelog = "KileCard - Aggiornamento $nextVersion`n`n- " + ($messages -join "`n- ")
	$newChangelog += "`n"
}

$previousScene = [System.IO.File]::ReadAllText($changelogScenePath)
$changelogSceneWasUpdated = $false

try {
	if ($changedPaths.Count -gt 0) {
		[System.IO.File]::WriteAllText($changelogPath, $newChangelog, (New-Object System.Text.UTF8Encoding($false)))
		$changelogWasUpdated = $true
		Write-Output "Detected project changes in $($changedPaths.Count) file(s); changelog will be updated."
	} elseif (-not $hasBaseline) {
		Write-Output "No previous analysis baseline found. This run will create one."
	} else {
		Write-Output "No gameplay file changes detected."
	}

	$labelNodeMarker = '[node name="Label" type="Label" parent="CanvasLayer/Panel"'
	$labelNodeIndex = $previousScene.IndexOf($labelNodeMarker, [System.StringComparison]::Ordinal)
	$textPropertyIndex = -1
	if ($labelNodeIndex -ge 0) {
		$textPropertyIndex = $previousScene.IndexOf('text = "', $labelNodeIndex, [System.StringComparison]::Ordinal)
	}
	if ($textPropertyIndex -lt 0) {
		throw "Could not find the changelog label text in $changelogScenePath"
	}

	$contentStart = $textPropertyIndex + 'text = "'.Length
	$alignmentMatch = [regex]::Match($previousScene.Substring($contentStart), '(?m)^\s*horizontal_alignment = 1\s*$')
	if (-not $alignmentMatch.Success) {
		throw "Could not find the end of the changelog label text in $changelogScenePath"
	}
	$closingQuoteIndex = $previousScene.LastIndexOf('"', $contentStart + $alignmentMatch.Index)
	if ($closingQuoteIndex -lt $contentStart) {
		throw "Could not find the closing quote for the changelog label in $changelogScenePath"
	}

	$lineEnding = "`n"
	if ($previousScene.Contains("`r`n")) {
		$lineEnding = "`r`n"
	}
	$serializedChangelog = $newChangelog.TrimEnd([char[]]@(13, 10)).Replace("\", "\\").Replace('"', '\"').Replace("`r`n", "`n").Replace("`r", "`n").Replace("`n", $lineEnding)
	$updatedScene = $previousScene.Substring(0, $contentStart) + $serializedChangelog + $previousScene.Substring($closingQuoteIndex)
	if ($updatedScene -ne $previousScene) {
		[System.IO.File]::WriteAllText($changelogScenePath, $updatedScene, (New-Object System.Text.UTF8Encoding($false)))
		$changelogSceneWasUpdated = $true
		Write-Output "Synchronized the changelog text saved in ChangeLog.tscn."
	}

	$exportLog = Join-Path $env:TEMP ("kilecard-export-{0}.log" -f $PID)
	Write-Output "Exporting the current game..."
	& $GodotConsolePath --headless --path $projectRoot --export-release "Windows Desktop" $exePath *> $exportLog
	$exportExitCode = $LASTEXITCODE
	if ($exportExitCode -ne 0) {
		Write-Output ([System.IO.File]::ReadAllText($exportLog))
		throw "Game export failed. See $exportLog"
	}

	if (-not (Test-Path -LiteralPath $consoleExePath)) {
		throw "The exported console executable was not created: $consoleExePath"
	}

	$gameLog = Join-Path $env:TEMP ("kilecard-exe-{0}.log" -f $PID)
	Write-Output "Starting the exported game in the background..."
	& $consoleExePath --headless --quit-after 120 *> $gameLog
	$gameExitCode = $LASTEXITCODE
	$gameOutput = [System.IO.File]::ReadAllText($gameLog)
	if ($gameExitCode -ne 0 -or $gameOutput -match "(SCRIPT ERROR|Parse Error|ERROR:)") {
		Write-Output $gameOutput
		throw "The exported game failed its background startup check. See $gameLog"
	}

	$stateVersion = $currentVersion
	if ($changedPaths.Count -gt 0) {
		$stateVersion = $nextVersion
	}
	$state = [ordered]@{
		version = $stateVersion
		files = $currentHashes
	}
	$stateJson = ConvertTo-Json -InputObject $state -Depth 5
	[System.IO.File]::WriteAllText($statePath, $stateJson, (New-Object System.Text.UTF8Encoding($false)))
	Write-Output "Exported game started successfully. Analysis baseline saved."
} catch {
	if ($changelogWasUpdated) {
		[System.IO.File]::WriteAllText($changelogPath, $previousChangelog, (New-Object System.Text.UTF8Encoding($false)))
	}
	if ($changelogSceneWasUpdated) {
		[System.IO.File]::WriteAllText($changelogScenePath, $previousScene, (New-Object System.Text.UTF8Encoding($false)))
	}
	throw
}
