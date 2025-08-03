# PowerShell 5 Script for Automated Video Copy Process
# C:\Program Files\TeraCopy\TeraCopy.exe
#
# SETTINGS
#
# Mandatory Preferences: 
# - Window: Expanded
# - On finish: Close app
# - Always test after copy: On
# - Check free space: On
# - Use system write cache: On 
#
# Select on the main view: xxHash3-64
#

function Compare-FolderFiles($SourceFolder, $DestinationFolder) {

	Write-Host "[$(Get-CurrentDateTime)] Handling file comparison..."
    if (-not (Test-Path $SourceFolder)) {
        Write-Host "[$(Get-CurrentDateTime)] Source folder '$SourceFolder' does not exist." -ForegroundColor Red
        return 1
    }
    if (-not (Test-Path $DestinationFolder)) {
        Write-Host "[$(Get-CurrentDateTime)] Destination folder '$DestinationFolder' does not exist." -ForegroundColor Red
        return 1
    }

    $sourceFiles = Get-ChildItem -Path $SourceFolder -File -Recurse

    foreach ($srcFile in $sourceFiles) {

        $relativePath = $srcFile.FullName.Substring($SourceFolder.Length).TrimStart('\','/')

        $destFilePath = Join-Path $DestinationFolder $relativePath

        if (-not (Test-Path $destFilePath)) {
            Write-Host "[$(Get-CurrentDateTime)] File missing in destination: $relativePath" -ForegroundColor Red
            return 1
        }

        $destFile = Get-Item $destFilePath

        if ($srcFile.Length -ne $destFile.Length) {
            Write-Host "[$(Get-CurrentDateTime)] Size mismatch for file: $relativePath" -ForegroundColor Red
            return 1
        }

        if ($srcFile.CreationTime -ne $destFile.CreationTime) {
            Write-Host "[$(Get-CurrentDateTime)] Creation date mismatch for file: $relativePath" -ForegroundColor Red
            return 1
        }
    }

    return 0
}

function Get-CurrentDateTime {
    return (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
}

function Get-Drives {
    Get-PSDrive -PSProvider FileSystem |
        Where-Object { $_.Name -ne 'C' } |
        Select-Object Name, @{Name='Label';Expression={(Get-Volume -DriveLetter $_.Name).FileSystemLabel}}
}

function Prompt-Input($message, $uppercase = $false) {
    Write-Host $message -ForegroundColor Yellow
    $input = Read-Host
    if ($uppercase) { return $input.ToUpper() } else { return $input }
}

function Beep($count = 1, $duration = 500) {
    for ($i = 0; $i -lt $count; $i++) {
		if ($i -eq 2) {
			[console]::beep(1000, $duration * 2)
		}
		else {
			[console]::beep(1000, $duration)
		}
		Start-Sleep -Milliseconds 250
		}
}

do {
    Clear-Host
    Write-Host "Available Drives:" -ForegroundColor Yellow
    Get-Drives | Format-Table -AutoSize

    Write-Host ""
    $device     = Read-Host "Enter SOURCE drive letter (e.g. I)"
    $master     = Read-Host "Enter MASTER drive letter (e.g. H)"
    $slave      = Read-Host "Enter SLAVE drive letter (e.g. G)"
	$validNames = @("ELI", "GAB", "ALE")
	do {
		$name = (Read-Host "Who is using the script? (ELI, GAB, ALE)").ToUpper()
	} while ($name -notin $validNames)
	$validDevices = @("O4-INT", "O4-EST", "DRONE", "REFLEX")
	do {
		$deviceType = (Read-Host "Enter the device type (O4-INT, O4-EST, DRONE, REFLEX)").ToUpper()
	} while ($deviceType -notin $validDevices)
    $date = Get-Date -Format 'yyyy-MM-dd'
    $useToday = (Read-Host "Use today's date ($date)? (Y/N)").ToUpper()
    if ($useToday -ne 'Y' -and $useToday -ne '') {
        $date = Read-Host "Enter date in YYYY-MM-DD format"
    }

    # Summary
	Write-Host ""
    Write-Host "SUMMARY:" -ForegroundColor Blue
    Write-Host "SOURCE: ${device}:`\"
    Write-Host "MASTER: ${master}:`\"
    Write-Host "SLAVE:  ${slave}:`\"
    Write-Host "User: ${name}"
    Write-Host "Device Type: ${deviceType}"
    Write-Host "Date: ${date}"

    $confirm = (Read-Host "Proceed? (Y/N)").ToUpper()
} while ($confirm -ne 'Y')

do {
    $operationMode = (Read-Host "Choose operation mode: ALL or SYNC only").ToUpper()
} while ($operationMode -ne 'ALL' -and $operationMode -ne 'SYNC')

$startDate = Get-Date
Write-Host ""
Write-Host "[$(Get-CurrentDateTime)] SCRIPT: START" -ForegroundColor Blue

if ($operationMode -eq 'ALL') {
	# Move MP4 files
	$deviceRoot = "${device}:\$name-$deviceType"
	if (-not (Test-Path $deviceRoot)) { New-Item -ItemType Directory -Path $deviceRoot | Out-Null }
	try {
		Get-ChildItem -Path "${device}:\" -Filter *.MP4 -Recurse -ErrorAction Stop | Move-Item -Destination $deviceRoot -Force
		Write-Host "[$(Get-CurrentDateTime)] MP4 MOVED: OK" -ForegroundColor Green
	} catch {
		Write-Host "[$(Get-CurrentDateTime)] MP4 MOVED: ERROR" -ForegroundColor Red
		Beep 1 5000
		Read-Host "Press ENTER to continue..."
		exit
	}

	# If Reflex, move JPG and ARW
	if ($deviceType -eq "REFLEX") {
		$photoRoot = "${device}:\$name-$deviceType\Photo"
		if (-not (Test-Path $photoRoot)) { New-Item -ItemType Directory -Path $photoRoot | Out-Null }
		try {
			# Trova file con estensione .jpg o .arw e li sposta
			Get-ChildItem -Path "${device}:\" -Include *.jpg, *.arw -Recurse -ErrorAction Stop | Move-Item -Destination $photoRoot -Force
			Write-Host "[$(Get-CurrentDateTime)] JPG and ARW MOVED: OK" -ForegroundColor Green
		} catch {
			Write-Host "[$(Get-CurrentDateTime)] JPG and ARW MOVED: ERROR" -ForegroundColor Red
			Beep 1 5000
			Read-Host "Press ENTER to continue..."
			exit
		}
	}

	# COPY to MASTER
	$destinationRoot = "${master}:\Video\$date"
	if (-not (Test-Path $destinationRoot)) { New-Item -ItemType Directory -Path $destinationRoot -Force | Out-Null }

	Start-Process -NoNewWindow -FilePath "C:\Program Files\TeraCopy\TeraCopy.exe" -ArgumentList @(
		"Copy",
		"${deviceRoot}",
		"${destinationRoot}",
	#	"/SkipAll",
	    "/OverwriteDiffSize",
		"/Close"
	) -Wait

	$masterRoot = "${master}:\Video\$date\$name-$deviceType"
	$compareResult = Compare-FolderFiles $deviceRoot $masterRoot

	if ($compareResult -eq 0) {
		Write-Host "[$(Get-CurrentDateTime)] COPY: OK" -ForegroundColor Green
	} else {
		Write-Host "[$(Get-CurrentDateTime)] COPY: ERROR" -ForegroundColor Red
		Beep 1 5000
		Read-Host "Press ENTER to continue..."
		exit
	}

	# LOOP STRUCTURE management
	if ($deviceType -eq "O4-INT" -or $deviceType -eq "O4-EST") {

		$loopFiles = Get-ChildItem "$masterRoot\*_D_*.mp4" -File
		$grouped = $loopFiles | Group-Object { $_.BaseName -replace '_D_\d+$', '' }

		Write-Host "[$(Get-CurrentDateTime)] Handling loop structures..."

		foreach ($group in $grouped) {
			$folderName = "$masterRoot\$($group.Name)"
			if (!(Test-Path $folderName)) {
				New-Item -ItemType Directory -Path $folderName | Out-Null
			}

			foreach ($file in $group.Group) {
				Move-Item -Path $file.FullName -Destination $folderName
			}

			Write-Host "[$(Get-CurrentDateTime)] Archived loop: $($group.Name) [$($group.Group.Count) files]"
		}
		Write-Host "[$(Get-CurrentDateTime)] LOOP STRUCTURE: OK" -ForegroundColor Green
	}
}

# SYNC to SLAVE
$masterRoot = "${master}:\Video\$date\$name-$deviceType"
$slaveRoot = "${slave}:\Video\$date"
if (-not (Test-Path $slaveRoot)) { New-Item -ItemType Directory -Path $slaveRoot -Force | Out-Null }

Start-Process -NoNewWindow -FilePath "C:\Program Files\TeraCopy\TeraCopy.exe" -ArgumentList @(
    "Copy",
    "${masterRoot}",
    "${slaveRoot}",
#   "/SkipAll",
	"/OverwriteDiffSize",
    "/Close"
) -Wait

$slaveRoot = "${slave}:\Video\$date\$name-$deviceType"
$compareResult = Compare-FolderFiles $masterRoot $slaveRoot

if ($compareResult -eq 0) {
    Write-Host "[$(Get-CurrentDateTime)] SYNC: OK" -ForegroundColor Green
    Beep 3 500
} else {
    Write-Host "[$(Get-CurrentDateTime)] SYNC: ERROR" -ForegroundColor Red
    Beep 1 5000
	Read-Host "Press ENTER to continue..."
    exit
}
$endDate = Get-Date
$diffDate = $endDate - $startDate

# Extract hours and minutes
$hours = [math]::Floor($diffDate.TotalHours)
$minutes = $diffDate.Minutes

Write-Host "[$(Get-CurrentDateTime)] SCRIPT: COMPLETED for $name-$deviceType in $hours hour(s) and $minutes minute(s)" -ForegroundColor Blue
Write-Host ""
Read-Host "Press ENTER to continue..."
Write-Host ""
