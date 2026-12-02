#!/bin/bash
# Chạy kiểm thử CPU RV32I 5 tầng pipeline (Linux / macOS / Git Bash).
#
#   ./simulation/run_pipeline.sh                  # chạy cả 3 nhóm
#   ./simulation/run_pipeline.sh system           # chỉ một nhóm: verification | integration | system
#   ./simulation/run_pipeline.sh --vcd system     # ghi dạng sóng vào simulation/vcd/
#   ./simulation/run_pipeline.sh --trace system   # in từng lần ghi về Register File (kiểm thử hệ thống)
#
# Một testbench PASS khi vvp thoát bình thường và log có "RESULT: PASS".
# Log: simulation/logs/<tên>.log. Cảnh báo "$readmemh ... Not enough words" là bình thường
# (chương trình ngắn hơn 256 ô nhớ).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1

DEFINES=()
GROUPS_TO_RUN=()
for arg in "$@"; do
    case "$arg" in
        --vcd)   DEFINES+=(-DVCD); mkdir -p simulation/vcd ;;
        --trace) DEFINES+=(-DTRACE) ;;
        verification|integration|system) GROUPS_TO_RUN+=("$arg") ;;
        *) echo "Tham số không hợp lệ: $arg"; exit 2 ;;
    esac
done
[ ${#GROUPS_TO_RUN[@]} -eq 0 ] && GROUPS_TO_RUN=(verification integration system)

RTL_FILES=(rtl/common/*.v rtl/pipeline/*.v)
mkdir -p simulation/build simulation/logs

pass=0
fail=0
failed_tests=()

echo "=================================================================="
echo "   KIỂM THỬ CPU RV32I 5 TẦNG PIPELINE"
echo "=================================================================="
for group in "${GROUPS_TO_RUN[@]}"; do
    echo "--- $group ---"
    for test in tb/"$group"/*.v; do
        top=$(basename "$test" .v)
        out="simulation/build/$top.out"
        log="simulation/logs/$top.log"
        printf "  %-32s " "$top"
        if ! iverilog -g2012 "${DEFINES[@]}" -s "$top" -o "$out" "${RTL_FILES[@]}" "$test" > "$log" 2>&1; then
            echo "COMPILE FAIL (xem $log)"
            fail=$((fail + 1)); failed_tests+=("$top"); continue
        fi
        vvp -n "$out" >> "$log" 2>&1
        status=$?
        result=$(grep -m1 '^RESULT:' "$log")
        if [ $status -eq 0 ] && [[ "$result" == "RESULT: PASS"* ]]; then
            echo "PASS ${result#RESULT: PASS $top }"
            pass=$((pass + 1))
        else
            echo "FAIL (xem $log)"
            fail=$((fail + 1)); failed_tests+=("$top")
        fi
    done
done

echo "=================================================================="
echo "  Tổng: $((pass + fail)) testbench, $pass PASS, $fail FAIL"
if [ $fail -ne 0 ]; then
    printf "  Lỗi: %s\n" "${failed_tests[@]}"
    exit 1
fi
echo "=================================================================="
