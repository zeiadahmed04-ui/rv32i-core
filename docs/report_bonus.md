## Bonus: Assertions & Functional Coverage

### Assertions (`rtl/core_top.sv`, enabled in every run by `--assert`)
| Invariant | Assertion labels | Planted bug that made it fire |
| :--- | :--- | :--- |
| No double retirement (shadow sequence numbers) | `a_retire_once` | Bubble in MEM/WB retires a second time |
| No forwarding from squashed slots or x0 | `a_fwd_{a,b}_{exmem,memwb}` | x0 check removed from EX/MEM forwarding |
| Load data never forwarded from EX/MEM | `a_load_use` | Load-use stall disabled |
| Precise trap: flush, redirect, handler next in EX within 100 cycles | `a_trap_squash`, `a_handler_next`, `a_redirect_bound` | Faulting instruction not squashed; wrong trap target (`a_trap_squash`) |
| Memory stall freezes the pipeline | `a_stall_freeze` | MEM/WB register ignores the stall |

### Functional coverage (`make cov`)
`sw/coverage.py` runs every program in default, `+STATIC`, `+IDEAL` and `+REMAP` modes and merges the results into `coverage_out/summary.txt`.
Result with Verilator 5.020: 68/68 runs pass, 44/44 cover points hit (hazards, branches, exceptions, cache/TLB).
The first run hit 42/44; `tb/programs/bonus_coverage.s` was added for the two misses (trap with an older load in MEM, DTLB replacement).

### AI Usage (Bonus)
* **Tool:** Claude (Anthropic).
* **Prompt:** Uploaded the project with its README and asked: "ok all completed now we can start the bonus".
* **Generated:** the assertion and coverage block, `sw/coverage.py`, `tb/cov_main.cpp`, the `make cov` target, `bonus_coverage.s`, and this section.
* **Team verification and corrections:** _[fill in: what you reran, which waveforms you checked, anything you changed or rejected]_
