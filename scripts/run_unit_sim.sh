#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
command -v verilator >/dev/null || { echo "ERROR: Verilator is required" >&2; exit 127; }
mkdir -p build/sim_alu build/sim_prf
verilator --binary --timing -Wall -Wno-fatal --top-module tb_integer_alu \
  --Mdir build/sim_alu rtl/common/mx64_pkg.sv rtl/execution/integer_alu.sv \
  verification/unit/tb_integer_alu.sv
build/sim_alu/Vtb_integer_alu
verilator --binary --timing -Wall -Wno-fatal --top-module tb_physical_regfile \
  --Mdir build/sim_prf rtl/rename/physical_regfile.sv \
  verification/unit/tb_physical_regfile.sv
build/sim_prf/Vtb_physical_regfile
