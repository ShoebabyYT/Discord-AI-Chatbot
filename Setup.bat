@echo off
setlocal EnableExtensions
title Discord-AI-Chatbot Setup

set "ENV_KEY=OLLAMA_MODEL"
set "CTX_KEY=OLLAMA_NUM_CTX"

echo ==========================================
echo       Discord-AI-Chatbot Setup
echo ==========================================
echo.

where winget >nul 2>&1
if errorlevel 1 (
    echo winget is missing. Install App Installer from the Microsoft Store.
    pause
    exit /b 1
)

where python >nul 2>&1
if errorlevel 1 (
    echo Python is not installed.
    echo Install Python 3 from https://www.python.org/
    pause
    exit /b 1
)

where ollama >nul 2>&1
if errorlevel 1 (
    echo Installing Ollama...
    winget install --id Ollama.Ollama -e --accept-package-agreements --accept-source-agreements
    if errorlevel 1 (
        echo Ollama installation failed.
        pause
        exit /b 1
    )
)

set "OLLAMA_EXE=%LOCALAPPDATA%\Programs\Ollama\ollama.exe"
if exist "%OLLAMA_EXE%" (set "OLLAMA=%OLLAMA_EXE%") else (set "OLLAMA=ollama")

echo.
echo Checking Ollama...
"%OLLAMA%" --version >nul 2>&1
if errorlevel 1 (
    echo Ollama isn't available. Restart your terminal and try again.
    pause
    exit /b 1
)

"%OLLAMA%" list >nul 2>&1
if errorlevel 1 (
    echo Starting Ollama server...
    start "" /min "%OLLAMA%" serve
    timeout /t 5 /nobreak >nul
)
"%OLLAMA%" list >nul 2>&1
if errorlevel 1 (
    echo Could not connect to the Ollama server. Open Ollama and try again.
    pause
    exit /b 1
)

echo.
echo ==========================================
echo Detecting the optimal AI model for your PC hardware
echo ==========================================
echo.

rem Collect installed/available RAM, CPU details, and GPU adapter information.
rem The script uses conservative memory estimates to avoid selecting a model
rem that is likely to compete heavily with Windows and other running apps.
for /f "tokens=1-7 delims=|" %%A in ('powershell -NoProfile -ExecutionPolicy Bypass -Command ^
"$ErrorActionPreference='SilentlyContinue'; ^
$cs=Get-CimInstance Win32_ComputerSystem; ^
$os=Get-CimInstance Win32_OperatingSystem; ^
$cpu=Get-CimInstance Win32_Processor | Select-Object -First 1; ^
$total=[math]::Round($cs.TotalPhysicalMemory/1GB,1); ^
$free=[math]::Floor($os.FreePhysicalMemory/1MB); ^
$cores=[int]$cpu.NumberOfCores; ^
$threads=[int]$cpu.NumberOfLogicalProcessors; ^
$cpuName=([string]$cpu.Name).Trim(); ^
$gpus=@(Get-CimInstance Win32_VideoController); ^
$gpuNames=@(); $dedicated=0; ^
foreach($g in $gpus){ if($g.Name){$gpuNames += $g.Name}; if($g.AdapterRAM -and [double]$g.AdapterRAM -gt 0){$gb=[math]::Floor([double]$g.AdapterRAM/1GB); if($gb -gt $dedicated){$dedicated=$gb}} }; ^
$nvs=Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue; ^
if($nvs){try{$nv=& $nvs.Source --query-gpu=memory.total --format=csv,noheader,nounits 2>$null | Select-Object -First 1; if($nv -match '^\s*(\d+)'){$ngb=[math]::Floor([int]$Matches[1]/1024); if($ngb -gt $dedicated){$dedicated=$ngb}}}catch{}}; ^
$gpu=($gpuNames -join ', '); if(-not $gpu){$gpu='Unknown / not detected'}; ^
$family='Other'; if($gpu -match 'NVIDIA'){ $family='NVIDIA' } elseif($gpu -match 'AMD|Radeon'){ $family='AMD' } elseif($gpu -match 'Intel|Arc|UHD|Iris'){ $family='Intel' }; ^
$model='qwen2.5:1.5b'; $ctx=4096; $reason='Conservative fallback'; ^
if($free -ge 10 -and $total -ge 24 -and $cores -ge 6){$model='qwen2.5:7b';$ctx=8192;$reason='Enough available RAM, installed RAM, and CPU cores for 7B'} ^
elseif($free -ge 6 -and $total -ge 16 -and $cores -ge 4){$model='qwen2.5:3b';$ctx=4096;$reason='Balanced choice for available memory and CPU'}; ^
if($free -lt 4){$model='qwen2.5:1.5b';$ctx=2048;$reason='Low currently available system RAM'}; ^
if($cores -lt 4 -and $model -eq 'qwen2.5:7b'){$model='qwen2.5:3b';$ctx=4096;$reason='Reduced model for a lower-core CPU'}; ^
if($dedicated -ge 8 -and $free -ge 10 -and $total -ge 24 -and $cores -ge 6){$reason+='; GPU has at least 8 GB reported dedicated memory'}; ^
if($dedicated -gt 0){$vram=[string]$dedicated}else{$vram='Not reported'}; ^
Write-Output ($model+'|'+$ctx+'|'+$total+'|'+$free+'|'+$cores+'|'+$threads+'|'+$family); ^
Write-Output ('CPUINFO|'+$cpuName); ^
Write-Output ('GPUINFO|'+$gpu); ^
Write-Output ('VRAMINFO|'+$vram); ^
Write-Output ('WHYINFO|'+$reason)"') do (
    if "%%A"=="CPUINFO" (
        set "CPU_NAME=%%B"
    ) else if "%%A"=="GPUINFO" (
        set "GPU_NAME=%%B"
    ) else if "%%A"=="VRAMINFO" (
        set "GPU_MEMORY=%%B"
    ) else if "%%A"=="WHYINFO" (
        set "SELECTION_REASON=%%B"
    ) else (
        set "MODEL=%%A"
        set "NUM_CTX=%%B"
        set "RAM_GB=%%C"
        set "FREE_RAM_GB=%%D"
        set "CPU_CORES=%%E"
        set "CPU_THREADS=%%F"
        set "GPU_TYPE=%%G"
    )
)

if not defined MODEL (
    echo Hardware detection was incomplete. Using lightweight defaults.
    set "MODEL=qwen2.5:1.5b"
    set "NUM_CTX=2048"
    set "RAM_GB=Unknown"
    set "FREE_RAM_GB=Unknown"
    set "CPU_CORES=Unknown"
    set "CPU_THREADS=Unknown"
    set "GPU_TYPE=Unknown"
    set "GPU_NAME=Unknown / not detected"
    set "GPU_MEMORY=Not reported"
    set "CPU_NAME=Unknown"
    set "SELECTION_REASON=Safe fallback because hardware detection failed"
)

echo CPU: %CPU_NAME%
echo CPU cores / threads: %CPU_CORES% / %CPU_THREADS%
echo Installed system RAM: %RAM_GB% GB
echo Currently available system RAM: %FREE_RAM_GB% GB
echo GPU: %GPU_NAME%
echo GPU family: %GPU_TYPE%
echo Reported dedicated GPU memory: %GPU_MEMORY% GB
echo.
echo Recommended model: %MODEL%
echo Context window: %NUM_CTX% tokens
echo Selection reason: %SELECTION_REASON%
echo.
echo Memory fit is estimated conservatively. Actual usage varies by model,
echo context length, GPU offload, and other apps running on your PC.
echo Ollama manages GPU offload automatically when supported.

echo.
echo Checking model...
set "MODEL_FOUND="
for /f "skip=1 tokens=1" %%M in ('"%OLLAMA%" list') do if /i "%%M"=="%MODEL%" set "MODEL_FOUND=1"
if defined MODEL_FOUND (
    echo Model already installed: %MODEL%
) else (
    echo Downloading recommended model %MODEL%...
    "%OLLAMA%" pull %MODEL%
    if errorlevel 1 (
        echo Model download failed.
        pause
        exit /b 1
    )
)

echo.
set /p "DISCORD_TOKEN=Enter your Discord Bot Token: "
if not defined DISCORD_TOKEN (
    echo Discord bot token cannot be empty.
    pause
    exit /b 1
)

echo.
set /p "MODE_CONTROLLER_ID=Enter your Discord User ID: "
if not defined MODE_CONTROLLER_ID (
    echo Discord User ID cannot be empty.
    pause
    exit /b 1
)

echo.
echo Updating .env...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$f='.env'; $settings=@{ $env:ENV_KEY=$env:MODEL; $env:CTX_KEY=$env:NUM_CTX; 'DISCORD_TOKEN'=$env:DISCORD_TOKEN; 'MODE_CONTROLLER_ID'=$env:MODE_CONTROLLER_ID }; if (Test-Path $f) { $l=@(Get-Content $f) } else { $l=@() }; foreach ($k in $settings.Keys) { $found=$false; $l=@($l | ForEach-Object { if ($_ -match ('^\s*' + [regex]::Escape($k) + '\s*=')) { $found=$true; $k + '=' + $settings[$k] } else { $_ } }); if (-not $found) { $l += ($k + '=' + $settings[$k]) } }; Set-Content -Path $f -Value $l -Encoding ascii"
if errorlevel 1 (
    echo Failed to update .env
    pause
    exit /b 1
)

echo.
echo Installing Python requirements...
if not exist requirements.txt (
    echo requirements.txt was not found.
    pause
    exit /b 1
)
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
if errorlevel 1 (
    echo Failed to install Python requirements.
    pause
    exit /b 1
)

echo.
echo ==========================================
echo         Setup complete!
echo     Model in use: %MODEL%
echo     Context size: %NUM_CTX%
echo     Run Start.Bat to start the AI Bot!
echo         Have A Good Day
echo ==========================================
pause
endlocal
