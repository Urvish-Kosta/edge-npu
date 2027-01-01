// Runs jobs (memory image, descriptor list, expected results) on the NPU with an
// AXI4 memory model, and checks results, bus rules and stray writes.
//
// usage: Vnpu MODE LATENCY JOB...      MODE: fast (no stalls) or stall (random)
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <fstream>
#include <iterator>
#include <random>
#include <string>
#include <vector>
#include "Vnpu.h"
#include "verilated.h"

static Vnpu *dut;
#define d (*dut)
static std::vector<uint8_t> mem(1 << 22), owned;    // owned: 1 = may be written
static std::mt19937 rng(1);
static bool stall; static int latency;
static long now = 0; static int errors = 0;
struct Rd { uint32_t addr; int len; long ready; };
struct Wr { uint32_t addr; int beat; };
static std::deque<Rd> rq; static std::deque<Wr> aw; static std::deque<long> bq;
static long rbeats = 0, wbeats = 0;
static bool ar_hold = false, aw_hold = false, w_hold = false;
static uint32_t ar_a, aw_a; static uint64_t w_d;

static void bad(const char *m) { if (errors++ < 10) printf("FAIL %s at cycle %ld\n", m, now); }
static bool go() { return !stall || rng() % 3; }

static void tick() {
    d.clk = 0;
    d.m_arready = go() && rq.size() < 8;
    d.m_awready = go();
    d.m_wready = go();
    if (!d.m_rvalid) {
        if (!rq.empty() && rq.front().ready <= now && go()) {
            Rd &r = rq.front();
            d.m_rvalid = 1; memcpy(&d.m_rdata, &mem[r.addr], 8); d.m_rlast = r.len == 1; d.m_rresp = 0;
        }
    }
    d.m_bvalid = !bq.empty() && bq.front() <= now; d.m_bresp = 0;
    d.eval();
    // Bus rules: once valid, hold valid and payload until ready
    if (ar_hold && (!d.m_arvalid || d.m_araddr != ar_a)) bad("AR changed while waiting");
    if (aw_hold && (!d.m_awvalid || d.m_awaddr != aw_a)) bad("AW changed while waiting");
    if (w_hold && (!d.m_wvalid || d.m_wdata != w_d)) bad("W changed while waiting");
    ar_hold = d.m_arvalid && !d.m_arready; ar_a = d.m_araddr;
    aw_hold = d.m_awvalid && !d.m_awready; aw_a = d.m_awaddr;
    w_hold = d.m_wvalid && !d.m_wready; w_d = d.m_wdata;
    if (d.m_arvalid && d.m_arready) {
        uint32_t n = d.m_arlen + 1, a = d.m_araddr;
        if (n > 16 || a % 8 || (a >> 12) != ((a + 8 * n - 1) >> 12)) bad("illegal read burst");
        if (a + 8 * n > mem.size()) { bad("read out of range"); exit(1); }
        rq.push_back({a, (int)n, now + latency});
    }
    if (d.m_awvalid && d.m_awready) {
        if (d.m_awaddr % 64 || d.m_awlen != 7) bad("illegal write burst");
        aw.push_back({d.m_awaddr, 0});
    }
    static std::deque<uint64_t> wdata; static std::deque<bool> wlast;
    if (d.m_wvalid && d.m_wready) { wdata.push_back(d.m_wdata); wlast.push_back(d.m_wlast); wbeats++; }
    while (!wdata.empty() && !aw.empty()) {
        Wr &w = aw.front(); uint32_t a = w.addr + 8 * w.beat;
        if (a + 8 > mem.size() || !owned[a]) bad("write outside result areas");
        else memcpy(&mem[a], &wdata.front(), 8);
        if (wlast.front() != (w.beat == 7)) bad("WLAST position");
        wdata.pop_front(); wlast.pop_front();
        if (++w.beat == 8) { aw.pop_front(); bq.push_back(now + latency); }
    }
    bool rtake = d.m_rvalid && d.m_rready, btake = d.m_bvalid && d.m_bready;
    d.clk = 1; d.eval();
    if (rtake) { rbeats++; Rd &r = rq.front(); r.addr += 8; if (--r.len == 0) rq.pop_front(); d.m_rvalid = 0; }
    if (btake) bq.pop_front();
    now++;
}
static void wr(int a, uint32_t v) {
    d.s_awvalid = d.s_wvalid = 1; d.s_awaddr = a; d.s_wdata = v; d.s_bready = 1; d.eval();
    while (!d.s_awready) tick();
    tick(); d.s_awvalid = d.s_wvalid = 0;
    while (!d.s_bvalid) tick();
    tick();
}
static uint32_t rd(int a) {
    d.s_arvalid = 1; d.s_araddr = a; d.s_rready = 0; d.eval();
    while (!d.s_arready) tick();
    tick(); d.s_arvalid = 0;
    while (!d.s_rvalid) tick();
    uint32_t v = d.s_rdata; d.s_rready = 1; tick(); d.s_rready = 0;
    return v;
}
template <class T> static T get(const std::vector<char> &b, size_t &p) { T v; memcpy(&v, &b[p], sizeof v); p += sizeof v; return v; }
static std::vector<char> slurp(const std::string &p) {
    std::ifstream f(p, std::ios::binary);
    if (!f) { printf("FAIL cannot open %s\n", p.c_str()); exit(1); }
    return std::vector<char>((std::istreambuf_iterator<char>(f)), {});
}

int main(int argc, char **argv) {
    if (argc < 4) return 2;
    Verilated::randReset(2);                    // registers and memories start with random values
    Verilated::randSeed(argc);
    dut = new Vnpu;
    stall = !strcmp(argv[1], "stall"); latency = atoi(argv[2]);
    d.rst_n = 0; for (int i = 0; i < 4; i++) tick();
    d.rst_n = 1; for (int i = 0; i < 4; i++) tick();
    if (rd(0x20) != 0x4E505501) bad("ID register");
    long bytes = 0; int jobs = 0;
    for (int j = 3; j < argc; j++, jobs++) {
        auto img = slurp(std::string(argv[j]) + ".img"), exp = slurp(std::string(argv[j]) + ".exp");
        size_t p = 0;
        uint32_t da = get<uint32_t>(img, p), dn = get<uint32_t>(img, p); uint64_t macs = get<uint64_t>(img, p);
        std::fill(mem.begin(), mem.end(), 0xA5); owned.assign(mem.size(), 0);
        while (p < img.size()) { uint32_t a = get<uint32_t>(img, p), n = get<uint32_t>(img, p); memcpy(&mem[a], &img[p], n); p += n; }
        for (p = 0; p < exp.size();) {
            uint32_t a = get<uint32_t>(exp, p), r = get<uint32_t>(exp, p), c = get<uint32_t>(exp, p); p += 8;
            std::fill(owned.begin() + a, owned.begin() + a + r * c, 1); std::fill(mem.begin() + a, mem.begin() + a + r * c, 0xA5);
            p += r * c;
        }
        rbeats = wbeats = 0;
        wr(0x08, da); wr(0x0C, dn); wr(0x00, 3);
        long t0 = now;
        while (!d.irq) { tick(); if (now - t0 > 20000000) { bad("timeout"); return 1; } }
        if ((rd(0x04) & 7) != 2) bad("status after run");
        if (rd(0x1C) != dn) bad("tile counter");
        uint32_t cyc = rd(0x10), mac = rd(0x14), wait = rd(0x18);
        wr(0x04, 2); if (d.irq) bad("interrupt not cleared");
        for (p = 0; p < exp.size();) {              // Y layout: groups of 8 columns
            uint32_t a = get<uint32_t>(exp, p), r = get<uint32_t>(exp, p), c = get<uint32_t>(exp, p);
            uint32_t ur = get<uint32_t>(exp, p), uc = get<uint32_t>(exp, p); int wrong = 0;
            for (uint32_t i = 0; i < ur; i++) for (uint32_t k = 0; k < uc; k++, bytes++)
                wrong += mem[a + (k / 8) * 8 * r + i * 8 + k % 8] != (uint8_t)exp[p + i * c + k];
            if (wrong) { bad("wrong results"); printf("  %s: %d of %u\n", argv[j], wrong, ur * uc); }
            p += r * c;
        }
        if (!strncmp(argv[1], "fast", 4)) {
            const char *b = strrchr(argv[j], '/');
            printf("PERF job=%s latency=%d tiles=%u cycles=%u mac_cycles=%u wait=%u macs=%llu rbeats=%ld wbeats=%ld\n",
                   b ? b + 1 : argv[j], latency, dn, cyc, mac, wait, (unsigned long long)macs, rbeats, wbeats);
        }
    }
    printf("npu %s latency=%d: %d jobs, %ld result bytes checked, %d errors\n", argv[1], latency, jobs, bytes, errors);
    return errors != 0;
}
