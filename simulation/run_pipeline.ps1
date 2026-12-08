# Chạy kiểm thử CPU RV32I 5 tầng pipeline (Windows PowerShell).
#
#   ./simulation/run_pipeline.ps1                          # chạy cả 3 nhóm
#   ./simulation/run_pipeline.ps1 -Groups unit,system      # một hoặc vài nhóm: unit, integration, system
#   ./simulation/run_pipeline.ps1 -IcarusBin C:/iverilog/bin [-IcarusLib C:/iverilog/lib/ivl]
#
# Một testbench FAIL khi biên dịch lỗi, vvp thoát khác 0 ($fatal), hoặc log có dòng
#   "[FAIL]", "FAIL:", "RESULT: FAIL", "TESTS FAILED".
# integration, system: mỗi testbench tự so kết quả và in "RESULT: PASS ..." hoặc "RESULT: FAIL ...",
#   đồng thời ghi sóng simulation/vcd/<tên>.vcd (mở bằng GTKWave).
# unit: in dòng PASS của testbench nếu có; testbench chỉ tạo dạng sóng được báo OK.
# Testbench có bộ đếm hiệu năng in dòng "PERF ..."; script gom lại thành bảng hiệu năng ở cuối.
# Log: simulation/logs/<tên>.log. Cảnh báo "$readmemh ... Not enough words" là bình thường.
param(
    [string[]]$Groups = @('unit', 'integration', 'system'),
    [string]$IcarusBin = "$env:LOCALAPPDATA/Programs/IcarusVerilog/bin",
    [string]$IcarusLib
)
$ErrorActionPreference = 'Stop'
# Icarus in ra UTF-8; nếu không đặt, Windows PowerShell giải mã bằng code page OEM.
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding = $utf8
[Console]::OutputEncoding = $utf8
$OutputEncoding = $utf8

$repoRoot = Split-Path $PSScriptRoot -Parent
$originalPath = $env:PATH
Push-Location $repoRoot
try {
    $compiler = Join-Path $IcarusBin 'iverilog.exe'
    $runtime = Join-Path $IcarusBin 'vvp.exe'
    if (!(Test-Path $compiler)) {
        $found = Get-Command iverilog -CommandType Application -ErrorAction SilentlyContinue
        if ($found) {
            $compiler = $found.Source
            $runtime = (Get-Command vvp -CommandType Application).Source
        } else { throw "Khong tim thay Icarus: $compiler. Truyen -IcarusBin de chon thu muc bin." }
    }
    # vvp cần thấy các DLL nằm cạnh nó.
    $env:PATH = (Split-Path $compiler -Parent) + [IO.Path]::PathSeparator + $originalPath

    $compileOptions = @()
    $runtimeOptions = @()
    if ($IcarusLib) {
        $library = (Resolve-Path -LiteralPath $IcarusLib).Path
        $compileOptions = @('-B', $library)
        $runtimeOptions = @('-M-', '-M', $library)
    }

    New-Item -ItemType Directory -Force simulation/build, simulation/logs, simulation/vcd | Out-Null

    $rtl = @(Get-ChildItem rtl/common/*.v, rtl/pipeline/*.v |
             ForEach-Object { Resolve-Path -LiteralPath $_.FullName -Relative })
    $failPattern = '^(\[FAIL\]|FAIL:|RESULT: FAIL|FATAL)|TESTS FAILED'
    $pass = 0
    $failed = @()
    $perfLines = @()

    Write-Output '=================================================================='
    Write-Output '   KIEM THU CPU RV32I 5 TANG PIPELINE'
    Write-Output '=================================================================='
    foreach ($group in $Groups) {
        Write-Output "--- $group ---"
        foreach ($test in Get-ChildItem "tb/$group/*.v") {
            $top = $test.BaseName
            $out = "simulation/build/$top.out"
            $log = "simulation/logs/$top.log"
            $testPath = Resolve-Path -LiteralPath $test.FullName -Relative
            $compileOutput = @(& $compiler @compileOptions -g2012 -s $top -o $out @rtl $testPath 2>&1)
            if ($LASTEXITCODE -ne 0) {
                $compileOutput | Set-Content -Encoding UTF8 $log
                Write-Output ("  {0,-32} COMPILE FAIL (xem {1})" -f $top, $log)
                $failed += $top
                continue
            }
            $result = @(& $runtime @runtimeOptions -n $out 2>&1 | ForEach-Object { "$_" })
            $runExit = $LASTEXITCODE
            ($compileOutput + $result) | Set-Content -Encoding UTF8 $log
            $perfLines += @($result | Where-Object { $_ -like 'PERF*' })
            $failLine = $result | Where-Object { $_ -match $failPattern } | Select-Object -First 1
            $resultLine = $result | Where-Object { $_ -like 'RESULT: PASS*' } | Select-Object -First 1
            $passLine = $result | Where-Object { $_ -match '^PASS|PASSED' } | Select-Object -Last 1
            if ($runExit -ne 0 -or $failLine) {
                Write-Output ("  {0,-32} FAIL (xem {1})" -f $top, $log)
                $failed += $top
            } elseif ($resultLine) {
                Write-Output ("  {0,-32} {1}" -f $top, $resultLine)
                $pass++
            } elseif ($passLine) {
                Write-Output ("  {0,-32} {1}" -f $top, $passLine.Trim())
                $pass++
            } else {
                Write-Output ("  {0,-32} OK (chi tao dang song)" -f $top)
                $pass++
            }
        }
    }
    if ($perfLines.Count -ne 0) {
        Write-Output '=================================================================='
        Write-Output '  HIEU NANG (chu ky = lenh + 4 + 2 x nhay + stall)'
        Write-Output '  Speedup ly thuyet so voi single-cycle = 5 x lenh / chu ky (5 tang tre bang nhau)'
        Write-Output '  Chuong trinh     Lenh  Chu ky  Stall  Nhay    CPI    IPC  Speedup'
        foreach ($line in $perfLines) {
            if ($line -match '^PERF (.+): lenh=(\d+) chu_ky=(\d+) stall=(\d+) nhay=(\d+) CPI=([\d.]+) IPC=([\d.]+)') {
                $speedup = 5.0 * [int]$Matches[2] / [int]$Matches[3]
                Write-Output ("  {0,-14} {1,6} {2,7} {3,6} {4,5} {5,6} {6,6} {7,8:N2}" -f
                    $Matches[1], $Matches[2], $Matches[3], $Matches[4], $Matches[5], $Matches[6], $Matches[7], $speedup)
            } else {
                Write-Output "  $line"
            }
        }
    }
    Write-Output '=================================================================='
    Write-Output ("  Tong: {0} testbench, {1} PASS, {2} FAIL" -f ($pass + $failed.Count), $pass, $failed.Count)
    if ($failed.Count -ne 0) {
        Write-Output ("  Loi: " + ($failed -join ', '))
        exit 1
    }
} finally {
    $env:PATH = $originalPath
    Pop-Location
}
