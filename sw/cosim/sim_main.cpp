// C/RTL co-simulation on the host PC: the real C driver and ECDSA flows run against the RTL of
// ecdsa.v + interfacer.v, simulated by xsim through its C API (XSI).
// This is NOT the board: the AXI memory below is a simple model with fixed latency, there is no
// ACP port and no ARM. cpu_cycles() is simulated FPGA cycles * 6.5, a rough stand-in for CCNT.
// Any X on a CSR read or on DMA write data aborts the run.
#include "xsi_loader.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <stdexcept>
extern "C" {
#include "hw_if.h"
}

static Xsi::Loader *xsi;
static uint64_t cycles;
static const int DMA_LATENCY = 12;                  // cycles from address to data/response

enum { P_clk, P_resetn, P_awvalid, P_awready, P_awaddr, P_wvalid, P_wready, P_wdata, P_bvalid, P_bready,
       P_arvalid, P_arready, P_araddr, P_rvalid, P_rready, P_rdata,
       P_csr_awvalid, P_csr_awready, P_csr_awaddr, P_csr_wvalid, P_csr_wready, P_csr_wdata,
       P_csr_bvalid, P_csr_bready, P_csr_arvalid, P_csr_arready, P_csr_araddr, P_csr_rvalid,
       P_csr_rready, P_csr_rdata, P_N };
static const char *port_names[P_N] = {"clk", "resetn", "awvalid", "awready", "awaddr", "wvalid", "wready", "wdata",
       "bvalid", "bready", "arvalid", "arready", "araddr", "rvalid", "rready", "rdata",
       "csr_awvalid", "csr_awready", "csr_awaddr", "csr_wvalid", "csr_wready", "csr_wdata",
       "csr_bvalid", "csr_bready", "csr_arvalid", "csr_arready", "csr_araddr", "csr_rvalid",
       "csr_rready", "csr_rdata"};
static int port[P_N];

static void put(int p, uint32_t v) {
  s_xsi_vlog_logicval lv = {v, 0};
  xsi->put_value(port[p], &lv);
}

static uint32_t get(int p) {
  s_xsi_vlog_logicval lv = {0, 0};
  xsi->get_value(port[p], &lv);
  if (lv.bVal != 0) { fprintf(stderr, "X/Z on port %s\n", port_names[p]); exit(3); }
  return lv.aVal;
}

// C driver buffers live at real host addresses; DMA addresses are offsets from this anchor.
static char *dma_anchor;

extern "C" uint32_t hw_dma_addr(const void *p) {
  if (!dma_anchor) dma_anchor = (char *)((uintptr_t)p & ~(uintptr_t)127);
  ptrdiff_t off = (const char *)p - dma_anchor;
  if (off < 0 || off >= (1 << 20)) { fprintf(stderr, "DMA address out of range\n"); exit(2); }
  return (uint32_t)off;
}

enum { D_IDLE, D_RD_WAIT, D_RD_DATA, D_WR_DATA, D_WR_RESP };
static int dstate = D_IDLE, dcnt = 0;
static uint32_t daddr;

static void put_rdata(const char *src) {
  s_xsi_vlog_logicval lv[32];
  for (int i = 0; i < 32; i++) { memcpy(&lv[i].aVal, src + 4 * i, 4); lv[i].bVal = 0; }
  xsi->put_value(port[P_rdata], lv);
}

static void get_wdata(char *dst) {
  s_xsi_vlog_logicval lv[32];
  xsi->get_value(port[P_wdata], lv);
  for (int i = 0; i < 32; i++) {
    if (lv[i].bVal != 0) { fprintf(stderr, "X on DMA write data, word %d\n", i); exit(3); }
    memcpy(dst + 4 * i, &lv[i].aVal, 4);
  }
}

// One clock cycle. The AXI outputs used here only depend on state, so they are stable now.
static void tick() {
  int ar = 0, aw = 0, w = 0, r = 0, b = 0;
  switch (dstate) {
    case D_IDLE:
      if (get(P_arvalid))      { ar = 1; daddr = get(P_araddr); dstate = D_RD_WAIT; dcnt = DMA_LATENCY; }
      else if (get(P_awvalid)) { aw = 1; daddr = get(P_awaddr); dstate = D_WR_DATA; }
      break;
    case D_RD_WAIT:
      if (--dcnt == 0) dstate = D_RD_DATA;
      break;
    case D_RD_DATA:
      r = 1;
      put_rdata(dma_anchor + daddr);
      if (get(P_rready)) dstate = D_IDLE;
      break;
    case D_WR_DATA:
      if (get(P_wvalid)) {
        w = 1;
        get_wdata(dma_anchor + daddr);
        dstate = D_WR_RESP; dcnt = DMA_LATENCY;
      }
      break;
    case D_WR_RESP:
      if (--dcnt == 0) {
        b = 1;
        if (get(P_bready)) dstate = D_IDLE;
      }
      break;
  }
  put(P_arready, ar); put(P_awready, aw); put(P_wready, w); put(P_rvalid, r); put(P_bvalid, b);
  xsi->run(1);                   // settle combinational paths
  put(P_clk, 1); xsi->run(5);
  put(P_clk, 0); xsi->run(4);
  cycles++;
}

extern "C" void hw_write(int idx, uint32_t value) {
  put(P_csr_awaddr, idx * 4); put(P_csr_awvalid, 1);
  put(P_csr_wdata, value);    put(P_csr_wvalid, 1);
  xsi->run(1);
  while (!get(P_csr_awready)) tick();
  tick(); put(P_csr_awvalid, 0);
  xsi->run(1);
  while (!get(P_csr_wready)) tick();
  tick(); put(P_csr_wvalid, 0);
  put(P_csr_bready, 1);
  xsi->run(1);
  while (!get(P_csr_bvalid)) tick();
  tick(); put(P_csr_bready, 0);
  tick();
}

extern "C" uint32_t hw_read(int idx) {
  // A bus read from the ARM takes tens of FPGA cycles.
  for (int i = 0; i < 40; i++) tick();
  put(P_csr_araddr, idx * 4); put(P_csr_arvalid, 1);
  xsi->run(1);
  while (!get(P_csr_arready)) tick();
  tick(); put(P_csr_arvalid, 0);
  put(P_csr_rready, 1);
  xsi->run(1);
  while (!get(P_csr_rvalid)) tick();
  uint32_t v = get(P_csr_rdata);
  tick(); put(P_csr_rready, 0);
  tick();
  return v;
}

extern "C" uint32_t cpu_cycles(void) { return (uint32_t)(cycles * 13 / 2); }

extern "C" int app_main(void);

int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IOLBF, 0);
  if (argc != 2) { fprintf(stderr, "usage: %s xsim.dir/<snapshot>/xsimk.so\n", argv[0]); return 1; }
  int rc = 1;
  try {
    Xsi::Loader loader(argv[1], "librdi_simulator_kernel.so");
    xsi = &loader;
    s_xsi_setup_info info;
    memset(&info, 0, sizeof(info));
    loader.open(&info);
    for (int i = 0; i < P_N; i++) {
      port[i] = loader.get_port_number(port_names[i]);
      if (port[i] < 0) { fprintf(stderr, "no port %s\n", port_names[i]); return 1; }
    }
    for (int p : {P_clk, P_resetn, P_awready, P_wready, P_bvalid, P_arready, P_rvalid, P_csr_awvalid, P_csr_awaddr,
                  P_csr_wvalid, P_csr_wdata, P_csr_bready, P_csr_arvalid, P_csr_araddr, P_csr_rready})
      put(p, 0);
    static const char zeros[128] = {0};
    put_rdata(zeros);
    xsi->run(1);
    for (int i = 0; i < 10; i++) { put(P_clk, 1); xsi->run(5); put(P_clk, 0); xsi->run(5); }
    put(P_resetn, 1);
    for (int i = 0; i < 10; i++) { put(P_clk, 1); xsi->run(5); put(P_clk, 0); xsi->run(5); }
    rc = app_main();
    printf("simulated FPGA cycles: %llu\n", (unsigned long long)cycles);
    loader.close();
  } catch (std::exception &e) {
    fprintf(stderr, "XSI error: %s\n", e.what());
  }
  return rc;
}
