// Used only by "make cov": same event loop as Verilator's --binary main,
// plus an explicit write of coverage.dat (not automatic in all versions).
#include <memory>
#include "Vtb_core.h"
#include "verilated.h"
#include "verilated_cov.h"

int main(int argc, char** argv) {
    const std::unique_ptr<VerilatedContext> ctx{new VerilatedContext};
    ctx->traceEverOn(true);
    ctx->commandArgs(argc, argv);
    const std::unique_ptr<Vtb_core> top{new Vtb_core{ctx.get(), ""}};
    while (!ctx->gotFinish()) {
        top->eval();
        if (!top->eventsPending()) break;
        ctx->time(top->nextTimeSlot());
    }
    top->final();
    ctx->coveragep()->write("coverage.dat");
    return 0;
}
