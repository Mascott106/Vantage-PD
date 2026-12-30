 param (
    [string]$build = ".\Builds",
    [string]$source = ".\Source",
    [string]$name = (Get-Item -Path .).BaseName
 )

# Close Simulator
$sim = Get-Process "PlaydateSimulator" -ErrorAction SilentlyContinue

if ($sim)
{
    $sim | Stop-Process
    $count = 0
    while (!$sim.HasExited) 
    {
        Start-Sleep -Milliseconds 10
        $count += 1

        if ($count -ge 5)
        {
            $sim | Stop-Process -Force
        }
    }
}

$pdx = Join-Path -Path "$build" -ChildPath "$name.pdx"

# Create build folder if not present
New-Item -ItemType Directory -Force -Path "$build"

# Clean build folder
Remove-Item "$build\*" -Recurse -Force 

# Build
pdc -sdkpath "$Env:PLAYDATE_SDK_PATH" "$source" "$pdx"

if ($LASTEXITCODE -ne 0)
{
    Write-Host "Build failed, so there's nothing to run."
    exit 1
}

# Update the copy in the Simulator's main menu so it never falls behind
$installed = "$Env:PLAYDATE_SDK_PATH\Disk\Games\$name.pdx"

if (Test-Path "$installed")
{
    Remove-Item "$installed" -Recurse -Force
}

Copy-Item "$pdx" "$installed" -Recurse

# Run (Simulator)
& "$Env:PLAYDATE_SDK_PATH\bin\PlaydateSimulator.exe" "$pdx"
