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
    # Chỉ chạy testbench verification của các module dùng chung (rtl/common).
    # Testbench CPU V1 (tb_cpu_top) đã bị xóa; cpu_top.v vẫn được biên dịch kèm để bắt lỗi cú pháp.
    $tests = @(Get-ChildItem rtl/common/*.v | ForEach-Object { Get-Item "tb/verification/tb_$($_.BaseName)_full.v" })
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
        # Các testbench module cũ gọi $finish khi lỗi; vì vậy kiểm tra thêm bộ đếm lỗi của chúng.
        $joined = $result -join "`n"
        if ($runExit -ne 0 -or $joined -match '(?im)^\s*\[?FAIL\]?' -or
            $joined -match '(?im)(FAIL(?:ED)?|THAT BAI)\s*[:=]\s*[1-9]' -or
            $joined -match '(?i)\b[1-9][0-9]*\s+FAILED\b') {
            throw "Simulation FAIL: $top (xem $log)"
        }
    }
    Write-Output ">>> TOAN BO $($tests.Count) KIEM THU MODULE V1 DEU PASS! <<<"
} finally { Pop-Location }



