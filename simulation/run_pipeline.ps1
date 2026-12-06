# Chạy kiểm thử CPU RV32I 5 tầng pipeline (Windows PowerShell).
#
#   ./simulation/run_pipeline.ps1                          # chạy cả 4 nhóm
#   ./simulation/run_pipeline.ps1 -Groups unit,system      # một hoặc vài nhóm: unit, verification, integration, system
#   ./simulation/run_pipeline.ps1 -Vcd -Groups verification  # verification cũng ghi dạng sóng
#   ./simulation/run_pipeline.ps1 -IcarusBin C:/iverilog/bin [-IcarusLib C:/iverilog/lib/ivl]
#
# Một testbench FAIL khi biên dịch lỗi, vvp thoát khác 0 ($fatal), hoặc log có dòng
#   "[FAIL]", "FAIL:", "RESULT: FAIL", "TESTS FAILED".
# verification: phải có thêm dòng "RESULT: PASS".
# unit, integration, system: in dòng PASS của testbench nếu có; testbench chỉ tạo dạng sóng
#   được báo OK. Mở sóng bằng GTKWave rồi so với giá trị mong đợi ghi ở đầu file testbench.
# system: testbench in dòng "PERF ..." (số lệnh, chu kỳ, CPI); script gom lại thành bảng hiệu năng ở cuối.
# Log: simulation/logs/<tên>.log. Cảnh báo "$readmemh ... Not enough words" là bình thường.
param(
    [string[]]$Groups = @('unit', 'verification', 'integration', 'system'),
    [switch]$Vcd,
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

    $defines = @()
    $plusargs = @()
    if ($Vcd) { $defines += '-DVCD'; $plusargs += '+vcd' }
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
            $compileOutput = @(& $compiler @compileOptions -g2012 @defines -s $top -o $out @rtl $testPath 2>&1)
            if ($LASTEXITCODE -ne 0) {
                $compileOutput | Set-Content -Encoding UTF8 $log
                Write-Output ("  {0,-32} COMPILE FAIL (xem {1})" -f $top, $log)
                $failed += $top
                continue
            }
            $result = @(& $runtime @runtimeOptions -n $out @plusargs 2>&1 | ForEach-Object { "$_" })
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
            } elseif ($group -eq 'verification') {
                Write-Output ("  {0,-32} FAIL: thieu dong RESULT (xem {1})" -f $top, $log)
                $failed += $top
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
        Write-Output '  HIEU NANG (dem toi khi halt toi WB; chu ky = lenh + 4 + 2 x nhay + stall)'
        Write-Output '  Chuong trinh                 Lenh   NOP  Chu ky  Stall  Nhay    CPI  CPI co ich'
        foreach ($line in $perfLines) {
            if ($line -match '^PERF (.+): lenh=(\d+) nop=(\d+) chu_ky=(\d+) stall=(\d+) nhay=(\d+) CPI=([\d.]+) CPI_co_ich=([\d.]+)') {
                Write-Output ("  {0,-26} {1,6} {2,5} {3,7} {4,6} {5,5} {6,6} {7,11}" -f
                    $Matches[1], $Matches[2], $Matches[3], $Matches[4], $Matches[5], $Matches[6], $Matches[7], $Matches[8])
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
