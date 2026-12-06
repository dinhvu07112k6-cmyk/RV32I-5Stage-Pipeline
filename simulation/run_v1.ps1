param([string]$IcarusBin = "$env:LOCALAPPDATA/Programs/IcarusVerilog/bin")
$ErrorActionPreference = 'Stop'
# Icarus in ra UTF-8; nếu không đặt, Windows PowerShell giải mã bằng code page OEM.
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding = $utf8
[Console]::OutputEncoding = $utf8
$OutputEncoding = $utf8
$repoRoot = Split-Path $PSScriptRoot -Parent
Push-Location $repoRoot
try {
    $compiler = Join-Path $IcarusBin 'iverilog.exe'
    $runtime = Join-Path $IcarusBin 'vvp.exe'
    if (!(Test-Path $compiler)) { throw "Khong tim thay Icarus: $compiler. Truyen -IcarusBin de chon thu muc bin." }
    $rtl = @(Get-ChildItem rtl/common/*.v | ForEach-Object { "rtl/common/$($_.Name)" })
    $rtl += 'rtl/single_cycle/cpu_top.v'
    # Chạy testbench unit của các module dùng chung (rtl/common), mỗi module một testbench.
    # Testbench CPU V1 (tb_cpu_top) đã bị xóa; cpu_top.v vẫn được biên dịch kèm để bắt lỗi cú pháp.
    $tests = @(Get-ChildItem rtl/common/*.v | ForEach-Object { Get-Item "tb/unit/tb_$($_.BaseName).v" })
    foreach ($test in $tests) {
        $top = $test.BaseName
        $out = "simulation/$top.out"
        $log = "simulation/$top.log"
        $testPath = Resolve-Path -LiteralPath $test.FullName -Relative
        & $compiler -g2012 -s $top -o $out @rtl $testPath
        if ($LASTEXITCODE -ne 0) { throw "Compile FAIL: $top" }
        $result = @(& $runtime $out 2>&1)
        $runExit = $LASTEXITCODE
        $result | Set-Content -Encoding UTF8 $log
        $result | Write-Output
        # Cùng quy tắc với run_pipeline: dòng [FAIL], FAIL:, RESULT: FAIL, FATAL hoặc TESTS FAILED là lỗi.
        $failLine = $result | Where-Object { "$_" -match '^(\[FAIL\]|FAIL:|RESULT: FAIL|FATAL)|TESTS FAILED' } | Select-Object -First 1
        if ($runExit -ne 0 -or $failLine) {
            throw "Simulation FAIL: $top (xem $log)"
        }
    }
    Write-Output ">>> TOAN BO $($tests.Count) KIEM THU MODULE V1 DEU PASS! <<<"
} finally { Pop-Location }



