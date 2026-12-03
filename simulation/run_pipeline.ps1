# Chạy kiểm thử CPU RV32I 5 tầng pipeline (Windows PowerShell).
#
#   ./simulation/run_pipeline.ps1                          # chạy cả 3 nhóm
#   ./simulation/run_pipeline.ps1 -Groups system           # một hoặc vài nhóm: verification, integration, system
#   ./simulation/run_pipeline.ps1 -Vcd -Groups verification  # verification cũng ghi dạng sóng
#   ./simulation/run_pipeline.ps1 -IcarusBin C:/iverilog/bin
#
# verification: testbench tự kiểm tra, PASS khi vvp thoát bình thường và log có "RESULT: PASS".
# integration, system: testbench chỉ tạo dạng sóng, luôn ghi simulation/vcd/<tên>.vcd;
#   script báo OK nếu biên dịch và chạy được. Mở sóng bằng GTKWave rồi so với giá trị
#   mong đợi ghi ở đầu mỗi file testbench.
# Log: simulation/logs/<tên>.log. Cảnh báo "$readmemh ... Not enough words" là bình thường.
param(
    [string[]]$Groups = @('verification', 'integration', 'system'),
    [switch]$Vcd,
    [string]$IcarusBin = "$env:LOCALAPPDATA/Programs/IcarusVerilog/bin"
)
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
    if (!(Test-Path $compiler)) {
        $found = Get-Command iverilog -ErrorAction SilentlyContinue
        if ($found) { $compiler = $found.Source; $runtime = (Get-Command vvp).Source }
        else { throw "Khong tim thay Icarus: $compiler. Truyen -IcarusBin de chon thu muc bin." }
    }

    $defines = @()
    if ($Vcd) { $defines += '-DVCD'; New-Item -ItemType Directory -Force simulation/vcd | Out-Null }
    New-Item -ItemType Directory -Force simulation/build, simulation/logs, simulation/vcd | Out-Null

    $rtl = @(Get-ChildItem rtl/common/*.v, rtl/pipeline/*.v |
             ForEach-Object { Resolve-Path -LiteralPath $_.FullName -Relative })
    $pass = 0
    $failed = @()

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
            $compileOutput = @(& $compiler -g2012 @defines -s $top -o $out @rtl $testPath 2>&1)
            if ($LASTEXITCODE -ne 0) {
                $compileOutput | Set-Content -Encoding UTF8 $log
                Write-Output ("  {0,-32} COMPILE FAIL (xem {1})" -f $top, $log)
                $failed += $top
                continue
            }
            $result = @(& $runtime -n $out 2>&1)
            $runExit = $LASTEXITCODE
            ($compileOutput + $result) | Set-Content -Encoding UTF8 $log
            $line = ($result | Where-Object { "$_" -like 'RESULT:*' } | Select-Object -First 1)
            if ($runExit -eq 0 -and "$line" -like 'RESULT: PASS*') {
                Write-Output ("  {0,-32} {1}" -f $top, $line)
                $pass++
            } elseif ($runExit -eq 0 -and $group -ne 'verification') {
                Write-Output ("  {0,-32} OK -> simulation/vcd/{1}.vcd" -f $top, $top)
                $pass++
            } else {
                Write-Output ("  {0,-32} FAIL (xem {1})" -f $top, $log)
                $failed += $top
            }
        }
    }
    Write-Output '=================================================================='
    Write-Output ("  Tong: {0} testbench, {1} PASS, {2} FAIL" -f ($pass + $failed.Count), $pass, $failed.Count)
    if ($failed.Count -ne 0) {
        Write-Output ("  Loi: " + ($failed -join ', '))
        exit 1
    }
} finally { Pop-Location }
