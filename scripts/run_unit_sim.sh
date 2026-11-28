#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
command -v verilator >/dev/null || { echo "ERROR: Verilator is required" >&2; exit 127; }
mkdir -p build/sim_alu build/sim_prf build/sim_rename
verilator --binary --timing -Wall -Wno-fatal --top-module tb_integer_alu \
  --Mdir build/sim_alu rtl/common/mx64_pkg.sv rtl/execution/integer_alu.sv \
  verification/unit/tb_integer_alu.sv
build/sim_alu/Vtb_integer_alu
verilator --binary --timing -Wall -Wno-fatal --top-module tb_physical_regfile \
  --Mdir build/sim_prf rtl/rename/physical_regfile.sv \
  verification/unit/tb_physical_regfile.sv
build/sim_prf/Vtb_physical_regfile

verilator --binary --timing -Wall -Wno-fatal --top-module tb_reorder_buffer \
  --Mdir build/sim_rob rtl/scheduler/reorder_buffer.sv \
  verification/unit/tb_reorder_buffer.sv
build/sim_rob/Vtb_reorder_buffer

verilator --binary --timing -Wall -Wno-fatal --top-module tb_branch_checkpoint_manager \
  --Mdir build/sim_branch rtl/common/mx64_pkg.sv rtl/rename/branch_checkpoint_manager.sv \
  verification/unit/tb_branch_checkpoint_manager.sv
build/sim_branch/Vtb_branch_checkpoint_manager

verilator --binary --timing -Wall -Wno-fatal --top-module tb_rename_unit \
  --Mdir build/sim_rename rtl/rename/free_list.sv rtl/rename/rename_unit.sv \
  verification/unit/tb_rename_unit.sv
build/sim_rename/Vtb_rename_unit

mkdir -p build/sim_issue_queue
verilator --binary --timing -Wall -Wno-fatal --top-module tb_issue_queue \
  --Mdir build/sim_issue_queue rtl/common/mx64_pkg.sv rtl/scheduler/issue_queue.sv \
  verification/unit/tb_issue_queue.sv
build/sim_issue_queue/Vtb_issue_queue
