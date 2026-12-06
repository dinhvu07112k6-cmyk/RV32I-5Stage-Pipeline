#!/bin/bash
set -e

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

RTL_FILES=(rtl/common/*.v rtl/single_cycle/cpu_top.v)
# Chỉ chạy testbench verification của các module dùng chung (rtl/common).
# Testbench CPU V1 (tb_cpu_top) đã bị xóa; cpu_top.v vẫn được biên dịch kèm để bắt lỗi cú pháp.
TESTS=()
for mod in rtl/common/*.v; do
    TESTS+=("tb/verification/tb_$(basename "$mod" .v)_full.v")
done

echo "=========================================================="
echo "        CHẠY TOÀN BỘ KIỂM THỬ CPU RV32I V1 (LINUX)       "
echo "=========================================================="

for test in "${TESTS[@]}"; do
    top=$(basename "$test" .v)
    out="simulation/$top.out"
    log="simulation/$top.log"

    printf "Running %-30s ... " "$top"
    iverilog -g2012 -s "$top" -o "$out" "${RTL_FILES[@]}" "$test"
    if [ $? -ne 0 ]; then
        echo "COMPILE FAIL"
        exit 1
    fi

    vvp "$out" > "$log" 2>&1
    runExit=$?

    if [ $runExit -ne 0 ] || grep -qiE "^\s*\[?FAIL\]?|(FAIL(ED)?|THAT BAI)\s*[:=]\s*[1-9]|\b[1-9][0-9]*\s+FAILED\b" "$log"; then
        echo "SIMULATION FAIL (xem $log)"
        exit 1
    fi
    echo "OK"
done

echo "=========================================================="
echo ">>> TOÀN BỘ ${#TESTS[@]} KIỂM THỬ MODULE V1 ĐỀU PASS! <<<"
echo "=========================================================="

