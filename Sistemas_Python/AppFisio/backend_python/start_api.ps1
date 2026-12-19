$ErrorActionPreference = 'Stop'

$backendDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
$python = Join-Path $backendDirectory '.venv\Scripts\python.exe'

if (-not (Test-Path $python)) {
    throw "Python environment not found at '$python'. Create backend_python\.venv first."
}

$portIsOpen = Test-NetConnection -ComputerName 127.0.0.1 -Port 8000 `
    -InformationLevel Quiet -WarningAction SilentlyContinue

if ($portIsOpen) {
    $health = Invoke-RestMethod -Uri 'http://127.0.0.1:8000/health' `
        -TimeoutSec 5
    if ($health.status -ne 'ok') {
        throw 'Port 8000 is occupied by a service that is not the AppFisio API.'
    }

    Write-Output 'AppFisio API ready at http://127.0.0.1:8000'
    exit 0
}

$apiProcess = Start-Process -FilePath $python `
    -ArgumentList @('-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', '8000') `
    -WorkingDirectory $backendDirectory -WindowStyle Hidden -PassThru

for ($attempt = 0; $attempt -lt 30; $attempt++) {
    if ($apiProcess.HasExited) {
        throw "AppFisio API exited during startup with code $($apiProcess.ExitCode)."
    }

    $portIsOpen = Test-NetConnection -ComputerName 127.0.0.1 -Port 8000 `
        -InformationLevel Quiet -WarningAction SilentlyContinue
    if ($portIsOpen) {
        try {
            $health = Invoke-RestMethod -Uri 'http://127.0.0.1:8000/health' `
                -TimeoutSec 5
            if ($health.status -eq 'ok') {
                Write-Output "AppFisio API started (PID $($apiProcess.Id))."
                exit 0
            }
        } catch [System.Net.WebException] {
            # The listener can open just before the API finishes initializing.
        }
    }

    Start-Sleep -Seconds 1
}

Stop-Process -Id $apiProcess.Id -ErrorAction SilentlyContinue
throw 'AppFisio API did not become ready within 30 seconds.'
