param(
    [ValidateSet("compile", "unit", "integ", "all")]
    [string]$Target = "compile",
    [switch]$Wave
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$SimDir   = Join-Path $RepoRoot "sim"

function Resolve-Tool {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @(
        "D:\iverilog\bin\$Name.exe",
        "C:\iverilog\bin\$Name.exe"
    )
    foreach ($p in $candidates) {
        if (Test-Path $p) { return $p }
    }
    throw "Khong tim thay cong cu '$Name'. Hay them vao PATH hoac cai dat tai D:\iverilog\bin."
}

$Iverilog = Resolve-Tool -Name "iverilog"
$Vvp      = Resolve-Tool -Name "vvp"

function Invoke-CompileTop {
    Write-Host "=== [Compile Gate] dma_controller + dma_reg + dma_fsm + stub_dma_datapath ===" -ForegroundColor Cyan
    $outFile = "sim/top"
    $sources = @(
        "src/dma_reg.v",
        "src/dma_fsm.v",
        "src/dma_controller.v",
        "tb/stub_dma_datapath.v"
    )
    & $Iverilog -g2005 -Wall -o $outFile @sources
    if ($LASTEXITCODE -ne 0) {
        throw "Compile top that bai voi ma loi $LASTEXITCODE"
    }
    Write-Host "Compile top thanh cong: $outFile" -ForegroundColor Green
}

function Invoke-Sim {
    param(
        [string]$Name,
        [string[]]$Sources,
        [string[]]$Defines = @()
    )
    Write-Host "=== [Sim: $Name] ===" -ForegroundColor Cyan
    foreach ($s in $Sources) {
        if (-not (Test-Path $s)) {
            throw "Thieu file nguon: $s"
        }
    }
    $outFile = "sim/$Name"
    $iverilogArgs = @("-g2005", "-Wall", "-o", $outFile)
    if ($Wave) {
        $iverilogArgs += "-DDUMP_VCD"
    }
    foreach ($d in $Defines) {
        $iverilogArgs += "-D$d"
    }
    $iverilogArgs += $Sources

    & $Iverilog @iverilogArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Compile $Name that bai voi ma loi $LASTEXITCODE"
    }

    & $Vvp $outFile
    if ($LASTEXITCODE -ne 0) {
        throw "Chay mo phong $Name that bai voi ma loi $LASTEXITCODE"
    }
}

Push-Location $RepoRoot
try {
    switch ($Target) {
        "compile" {
            Invoke-CompileTop
        }
        "unit" {
            Invoke-Sim -Name "tb_a" -Defines @("PART_A_ONLY") -Sources @(
                "src/dma_reg.v",
                "tb/tb_dma_reg.v"
            )
            Invoke-Sim -Name "tb_b" -Defines @("PART_B_ONLY") -Sources @(
                "src/dma_reg.v",
                "tb/tb_dma_reg.v"
            )
            Invoke-Sim -Name "tb_ab" -Sources @(
                "src/dma_reg.v",
                "tb/tb_dma_reg.v"
            )
        }
        "integ" {
            Invoke-Sim -Name "tb_top" -Sources @(
                "src/dma_reg.v",
                "src/dma_fsm.v",
                "src/dma_controller.v",
                "tb/stub_dma_datapath.v",
                "tb/tb_dma_top.v"
            )
        }
        "all" {
            Invoke-CompileTop
            if (Test-Path "tb/tb_dma_reg.v") {
                Invoke-Sim -Name "tb_a" -Defines @("PART_A_ONLY") -Sources @(
                    "src/dma_reg.v",
                    "tb/tb_dma_reg.v"
                )
                Invoke-Sim -Name "tb_b" -Defines @("PART_B_ONLY") -Sources @(
                    "src/dma_reg.v",
                    "tb/tb_dma_reg.v"
                )
                Invoke-Sim -Name "tb_ab" -Sources @(
                    "src/dma_reg.v",
                    "tb/tb_dma_reg.v"
                )
            }
            if (Test-Path "tb/tb_dma_top.v") {
                Invoke-Sim -Name "tb_top" -Sources @(
                    "src/dma_reg.v",
                    "src/dma_fsm.v",
                    "src/dma_controller.v",
                    "tb/stub_dma_datapath.v",
                    "tb/tb_dma_top.v"
                )
            }
        }
    }
}
finally {
    Pop-Location
}
