param(
    [string]$IcarusBin,
    [string]$IcarusLib,
    [switch]$Vcd
)

$ErrorActionPreference = 'Stop'
if ($IcarusBin) {
    $compiler = Join-Path $IcarusBin 'iverilog.exe'
    $runner = Join-Path $IcarusBin 'vvp.exe'
} else {
    $compiler = (Get-Command iverilog -CommandType Application -ErrorAction Stop).Source
    $runner = (Get-Command vvp -CommandType Application -ErrorAction Stop).Source
}

$compileOptions = @()
$runtimeOptions = @()
$originalPath = $env:PATH
if ($IcarusLib) {
    $library = (Resolve-Path -LiteralPath $IcarusLib).Path
    $compileOptions = @('-B', $library)
    $runtimeOptions = @('-M-', '-M', $library)
}

$repoRoot = Split-Path $PSScriptRoot -Parent
Push-Location $repoRoot
try {
    $env:PATH = (Split-Path $compiler -Parent) + [IO.Path]::PathSeparator + $originalPath
    New-Item -ItemType Directory -Path simulation -Force | Out-Null
    $sources = @(foreach ($folder in @('rtl/common', 'rtl/pipeline')) {
        Get-ChildItem -LiteralPath $folder -Filter '*.v' |
            ForEach-Object { "$folder/$($_.Name)" }
    })
    $tests = @(
        'tb/unit/tb_forwarding_unit.v',
        'tb/unit/tb_load_use_stall_unit.v',
        'tb/unit/tb_control_flush_unit.v',
        'tb/unit/tb_pipe_if_id.v',
        'tb/unit/tb_pipe_id_ex.v',
        'tb/unit/tb_pipe_mem_wb.v',
        'tb/unit/tb_pipeline_writeback.v',
        'tb/integration/tb_pipeline_pc.v',
        'tb/integration/tb_cpu_pipeline_hazards.v'
    )
    foreach ($test in $tests) {
        $top = [IO.Path]::GetFileNameWithoutExtension($test)
        $binary = "simulation/$top.out"
        & $compiler @compileOptions -g2012 -s $top -o $binary @sources $test
        if ($LASTEXITCODE -ne 0) { throw "Compile failed: $top" }
        $runOptions = @($binary)
        if ($Vcd) { $runOptions += '+vcd' }
        & $runner @runtimeOptions @runOptions 2>&1 |
            Tee-Object -FilePath "simulation/$top.log"
        if ($LASTEXITCODE -ne 0) { throw "Test failed: $top" }
    }
    Write-Output "PASS: $($tests.Count) pipeline testbenches"
} finally {
    $env:PATH = $originalPath
    Pop-Location
}
