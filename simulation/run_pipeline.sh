#!/bin/bash
# Chạy kiểm thử CPU RV32I 5 tầng pipeline (Linux / macOS / Git Bash).
#
#   ./simulation/run_pipeline.sh                  # chạy cả 4 nhóm
#   ./simulation/run_pipeline.sh unit system      # một hoặc vài nhóm: unit | verification | integration | system
#   ./simulation/run_pipeline.sh --vcd verification   # verification cũng ghi dạng sóng
#
# Một testbench FAIL khi biên dịch lỗi, vvp thoát khác 0 ($fatal), hoặc log có dòng
#   "[FAIL]", "FAIL:", "RESULT: FAIL", "TESTS FAILED".
# verification: phải có thêm dòng "RESULT: PASS".
# unit, integration, system: in dòng PASS của testbench nếu có; testbench chỉ tạo dạng sóng
#   được báo OK. Mở sóng: gtkwave simulation/vcd/<tên>.vcd rồi so với giá trị mong đợi
#   ghi ở đầu mỗi file testbench.
# Log: simulation/logs/<tên>.log. Cảnh báo "$readmemh ... Not enough words" là bình thường
# (chương trình ngắn hơn 256 ô nhớ).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1

DEFINES=()
PLUSARGS=()
GROUPS_TO_RUN=()
for arg in "$@"; do
    case "$arg" in
        --vcd)   DEFINES+=(-DVCD); PLUSARGS+=(+vcd); mkdir -p simulation/vcd ;;
        unit|verification|integration|system) GROUPS_TO_RUN+=("$arg") ;;
        *) echo "Tham số không hợp lệ: $arg"; exit 2 ;;
    esac
done
[ ${#GROUPS_TO_RUN[@]} -eq 0 ] && GROUPS_TO_RUN=(unit verification integration system)

RTL_FILES=(rtl/common/*.v rtl/pipeline/*.v)
FAIL_PATTERN='^(\[FAIL\]|FAIL:|RESULT: FAIL|FATAL)|TESTS FAILED'
mkdir -p simulation/build simulation/logs simulation/vcd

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
        vvp -n "$out" "${PLUSARGS[@]}" >> "$log" 2>&1
        status=$?
        result=$(grep -a -m1 '^RESULT: PASS' "$log")
        summary=$(grep -a -E '^PASS|PASSED' "$log" | tail -n1 | sed 's/^ *//')
        if [ $status -ne 0 ] || grep -a -qE "$FAIL_PATTERN" "$log"; then
            echo "FAIL (xem $log)"
            fail=$((fail + 1)); failed_tests+=("$top")
        elif [ -n "$result" ]; then
            echo "PASS ${result#RESULT: PASS $top }"
            pass=$((pass + 1))
        elif [ "$group" = verification ]; then
            echo "FAIL: thiếu dòng RESULT (xem $log)"
            fail=$((fail + 1)); failed_tests+=("$top")
        elif [ -n "$summary" ]; then
            echo "$summary"
            pass=$((pass + 1))
        else
            echo "OK (chỉ tạo dạng sóng)"
            pass=$((pass + 1))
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
