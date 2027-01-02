# Ratatoskr v7.2.0 — TLS Engine Benchmark & Tuning Guide: BouncyCastle vs OpenSSL

Load-test comparison of the two TLS engines available in Ratatoskr v7:

- **BC** — the BouncyCastle JSSE provider (pure Java).
- **OSSL** — the system OpenSSL 3.5.4 library linked statically into the native binary and driven through the Panama FFI. This is the **default engine since v7**. If OpenSSL is unavailable at runtime, Ratatoskr falls back to BC silently and logs the choice at startup.

Supersedes the v7.0.0 benchmark (same methodology, faster backends, absolute numbers are not directly comparable — see Limitations).

## Test environment

| Item | Value |
|---|---|
| Binary | `/usr/lib/ratatoskr/ratatoskr`, v7.2.0 release (`ratatoskr-v7-avx2` .deb, built 2026-12-29 21:55 UTC, x86-64-v3), md5 `cc207a04750974c29856a95621b9f65f` |
| JVM heap | `-XX:InitialHeapSize=32m -XX:MaxHeapSize=32m` (release default; swept separately below) |
| Machine | 20 cores, 31 GB RAM, localhost loopback |
| Load | 1000 concurrent churn connections per cell (connect → handshake → request → disconnect), 45 s per cell, 4 generator processes × 250 workers |
| Route pool | `poolSize: 1200` |
| Process model | one fresh Ratatoskr process per cell (single route), as in the v7.0.0 run |
| Certificates | RSA-2048, ECDSA P-384 and Ed25519, all under one test CA |
| Backends | asyncio HTTP (plain) and asyncio TLS servers, SO_REUSEPORT, 2–4 processes per port |
| Metrics | RSS/threads/CPU from `/proc/<pid>`, handshake/throughput from the churn generator, `connections_total` / `proxy_traffic_bytes_total` from `/metrics` |

Six route topologies were tested with each engine (12 cells, zero process deaths, graceful shutdown in every run):

| Combo | Meaning |
|---|---|
| raw → raw | control: no TLS on either side, engine code path not used |
| TLS → raw | Ratatoskr terminates client TLS (P-384 gateway cert), forwards plaintext to target |
| TLS → raw (ed25519 gw) | same, Ed25519 gateway certificate |
| raw → TLS | plaintext client, Ratatoskr opens TLS to the target (P-384 target cert) |
| raw → TLS (ed25519 tgt) | same, Ed25519 target certificate |
| mTLS → mTLS | TLS on both sides with client certificate verification (P-384 on both legs) |

## Results (release-default 32 MB heap)

`hs/s` = completed churn iterations (connect + handshake + request) per second, `p50/p95` = handshake-phase latency percentiles under the churn storm. CPU is percent of one core (max 2000% on 20 cores).

| Combo | Cert (gw–tgt) | Engine | Startup ms | RSS base/peak MB | CPU avg/peak % | hs/s | hs p50 ms | hs p95 ms | Threads |
|---|---|---|---|---|---|---|---|---|---|
| raw → raw | — | BC | 545 | 116.0 / 159.6 | 589 / 720 | 13454 | 8.5 | 26.3 | 58 |
| raw → raw | — | OSSL | 579 | 118.9 / 162.1 | 584 / 712 | 12971 | 7.9 | 27.2 | 58 |
| TLS → raw | P-384 | BC | 600 | 216.8 / 267.2 | 694 / 824 | 1542 | 471 | 1382 | 59 |
| TLS → raw | P-384 | OSSL | 572 | 120.9 / 401.9 | 483 / 676 | 1888 | 261 | 491 | 58 |
| TLS → raw | Ed25519–P-384 | BC | 602 | 216.9 / 266.1 | 692 / 848 | 2445 | 195 | 1259 | 59 |
| TLS → raw | Ed25519–P-384 | OSSL | 569 | 120.9 / 435.8 | 450 / 586 | 2936 | 147 | 264 | 58 |
| raw → TLS | — P-384 | BC | 593 | 216.9 / 268.3 | 755 / 902 | 1056 | 0.5 | 1.6 | 59 |
| raw → TLS | — P-384 | OSSL | 558 | 121.0 / 424.6 | 659 / 867 | 1859 | 0.7 | 17.9 | 58 |
| raw → TLS | — Ed25519 | BC | 595 | 216.8 / 268.0 | 810 / 958 | 1899 | 0.5 | 1.5 | 59 |
| raw → TLS | — Ed25519 | OSSL | 560 | 120.8 / 275.0 | 867 / 1054 | 2861 | 0.6 | 5.6 | 58 |
| mTLS → mTLS | P-384–P-384 | BC | 614 | 235.0 / 287.5 | 716 / 836 | 424 | 2748 | 2999 | 59 |
| mTLS → mTLS | P-384–P-384 | OSSL | 559 | 121.6 / 409.6 | 719 / 972 | 931 | 409 | 1150 | 58 |

### Delta (OSSL − BC) on TLS routes

| Combo | Δ RSS base MB | Δ RSS peak MB | Δ CPU avg % | Δ hs/s | Δ hs p50 ms | Δ hs p95 ms |
|---|---|---|---|---|---|---|
| TLS → raw (P-384) | −95.9 | +134.7 | −211 (−30%) | +346 (+22%) | −210 | −891 |
| TLS → raw (Ed25519 gw) | −96.0 | +169.7 | −242 (−35%) | +491 (+20%) | −48 | −995 |
| raw → TLS (P-384 tgt) | −95.9 | +156.3 | −96 (−13%) | +803 (+76%) | +0.2 | +16.3 |
| raw → TLS (Ed25519 tgt) | −96.0 | +7.0 | +57 (+7%) | +962 (+51%) | +0.1 | +4.1 |
| mTLS → mTLS (P-384) | −113.4 | +122.1 | +3 (≈0%) | +507 (+120%) | −2339 | −1849 |

## Heap sweep (same cells, heap overridden via `JVM_ARGS`)

| Engine | Combo | Heap | hs/s | hs p50 ms | hs p95 ms | RSS base/peak MB | CPU avg % |
|---|---|---|---|---|---|---|---|
| OSSL | TLS → raw P-384 | 32m (default) | 1890 | 255 | 489 | 121 / 404 | 477 |
| OSSL | TLS → raw P-384 | 128m | 1981 | 263 | 466 | 122 / 498 | 447 |
| OSSL | TLS → raw P-384 | 512m | 1993 | 261 | 457 | 123 / 668 | 440 |
| OSSL | mTLS | 32m | 932 | 398 | 1166 | 122 / 409 | 730 |
| OSSL | mTLS | 128m | 981 | 455 | 924 | 123 / 540 | 690 |
| OSSL | mTLS | 512m | 980 | 463 | 860 | 123 / 685 | 696 |
| BC | TLS → raw P-384 | 32m | 1545 | 492 | 1320 | 217 / 267 | 693 |
| BC | TLS → raw P-384 | 128m | 1820 (+18%) | 292 | 414 | 219 / 351 | 586 |
| BC | TLS → raw P-384 | 512m | 1928 (+25%) | 273 | 365 | 219 / 741 | 527 |
| BC | mTLS | 32m | 420 | 2653 | 3026 | 235 / 288 | 711 |
| BC | mTLS | 128m | 814 (+94%) | 866 | 1526 | 238 / 385 | 775 |
| BC | mTLS | 512m | 887 (+111%) | 717 | 1192 | 238 / 705 | 786 |

The 32 MB default is the BC bottleneck under mTLS churn: raising it to 128 MB doubles throughput and cuts p50 from 2.7 s to 0.9 s. OSSL is nearly heap-insensitive in this range (GC pressure stays low because OpenSSL crypto lives outside the Java heap).

A separate experiment with six TLS routes in a single process (the v7.0.0 all-routes layout) drove BC into a fatal `OutOfMemoryError: Garbage-collected heap size exceeded` at the 32 MB default during the mTLS storm; OSSL survived the identical config. Many TLS routes + churn + BC → raise the heap.

## Carrier-thread sweep (OSSL, `-XX:ActiveProcessorCount`, default = 20 = cores)

| Combo | APC | hs/s | hs p50 ms | hs p95 ms | CPU avg % | Threads |
|---|---|---|---|---|---|---|
| raw → raw | 4 | 14228 | 4.1 | 24.2 | 407 | 29 |
| raw → raw | 8 | 13418 | 8.0 | 28.3 | 550 | 37 |
| raw → raw | 20 (default) | 12971 | 7.9 | 27.2 | 584 | 58 |
| TLS → raw P-384 | 4 | 1560 | 448 | 618 | 275 | 28 |
| TLS → raw P-384 | 8 | 1833 | 294 | 509 | 380 | 37 |
| TLS → raw P-384 | 20 (default) | 1888 | 261 | 491 | 483 | 58 |
| mTLS | 4 | 684 | 555 | 1113 | 365 | 28 |
| mTLS | 8 | 867 | 394 | 804 | 562 | 38 |
| mTLS | 20 (default) | 931 | 409 | 1150 | 730 | 58 |

Virtual threads ride on a ForkJoinPool whose parallelism equals the processor count; `ActiveProcessorCount` scales it. Platform-thread overhead is ~24 threads (accept loops, Jetty/Javalin pool, GC workers) on top of the carrier count. Plain-text churn is most efficient with few carriers (+10% ops at 70% of the CPU); TLS-terminating and mTLS workloads need the default (or 8) to keep handshake parallelism.

`-XX:ParallelGCThreads=1` (the README recommendation for ≤512 MB machines) was verified on the mTLS cell: it works, costs ~10% throughput (842 vs 931 hs/s), improves p50 (171 vs 398 ms) and worsens p95 (1365 vs 1150 ms).

## Pool memory model (idle RSS, OSSL, no load)

| poolSize | Idle RSS |
|---|---|
| 50 | 82 MB |
| 1200 | 120 MB |
| 5000 | 245 MB |

≈ **78 MB baseline + ~33 KB per pool slot per route** (the six relay buffers per connection are direct/off-heap and commit lazily). The heap setting does not limit this; it only bounds the Java-side objects.

## Key findings

1. **Memory baseline.** OSSL holds ~121 MB RSS whether the route uses TLS or not; BC starts at ~116 MB plaintext and jumps to ~217–238 MB as soon as a TLS context exists. On TLS routes OSSL's baseline is ~96–113 MB lower. Under the churn storm OSSL's *peak* RSS is higher on TLS routes (275–436 MB vs 266–288 MB) — direct-buffer and G1 churn — but the baseline advantage and the much lower CPU dominate for sizing.

2. **Throughput.** OSSL completes +20…+22% more churn iterations on gateway-terminated TLS, +51…+76% when Ratatoskr talks TLS to the target, and **+120% on mTLS** (931 vs 424 hs/s). The v7.0.0 anomaly where BC squeezed out more handshakes on TLS → raw is gone in v7.2.0.

3. **Latency tail.** OSSL's p95 is 2.6–2.8× better on gateway termination (491/264 ms vs 1382/1259 ms) and mTLS (1150 vs 2999 ms). BC's raw → TLS client leg still has the sharpest absolute handshake latency (p95 1.6 ms) because it never queues — but at half the throughput.

4. **CPU.** OSSL is 30–35% cheaper on gateway termination, ~equal on mTLS, and slightly dearer (+7%) on the Ed25519 target leg.

5. **Heap matters most for BC.** BC mTLS at the 32 MB default is the worst cell in the whole matrix (420 hs/s, p50 2.7 s); 128 MB doubles it. OSSL is nearly insensitive between 32 and 512 MB. A multi-route BC instance under storm can OOM at 32 MB outright.

6. **Carriers.** Fewer carrier threads help plain churn (less scheduling contention) and hurt TLS/mTLS (less handshake parallelism). Default (= cores) is the safe choice; 4–8 suits plain-text-dominant deployments on small machines.

7. **Reliability.** Zero handshake failures and zero connection errors in 12/12 cells for both engines (the only OSSL raw → TLS request failures traced to the Python target backend dropping connections under the storm, not to the proxy). Pool overflow behaves as designed: excess connections are `rejected`, the process stays healthy.

## Recommendations for end users

Sizing knobs live in `/usr/lib/ratatoskr/ratatoskr.args` (`JVM_ARGS` line, space-separated, one `-XX:Flag=value` per token) and in the route config (`poolSize`, `engine`).

1. **Engine: keep the default `engine: OSSL`.** Lower memory baseline, more throughput and a far better latency tail on every TLS topology. BC is the automatic fallback when the static OpenSSL build cannot load; the startup log line (`Will be used the ... engine for TLS-operations`) tells you which is active.
2. **Heap: 32 MB is enough for OSSL** in every topology tested (measured floor stays far below it). **Raise to 128 MB when using BC** (`-XX:InitialHeapSize=128m -XX:MaxHeapSize=128m`), and 256–512 MB for BC mTLS-heavy gateways or instances with many TLS routes. Peak RSS grows roughly with the heap (G1 expands toward the max), so budget RAM accordingly.
3. **RAM budget per instance** ≈ 80 MB baseline + ~33 KB × `poolSize` per route + engine overhead (+~100 MB for BC TLS contexts) + heap max. Example: 10 TLS routes × pool 500 on BC ≈ 10 × (80 + 17 + 100) MB ≈ 2 GB before the heap.
4. **Carrier threads: leave `ActiveProcessorCount` unset** (defaults to core count) for TLS/mTLS workloads. Only drop it to 4–8 on small machines whose traffic is mostly plain TCP churn — that configuration measured +10% throughput at 70% of the CPU. Platform-thread overhead is ~24 threads plus the carrier count; it is not a per-connection cost (connections run on virtual threads).
5. **`ParallelGCThreads=1`** only on machines with ≤512 MB RAM (README guidance, verified: ~10% throughput cost on mTLS).
6. **`poolSize` is the real concurrency limit**: one slot = one simultaneous client connection on that route (buffers ~33 KB RSS each). Overload is rejected cleanly (`connections_total{type=rejected}` grows), never fatal. Size it to the expected peak concurrency per route, not to total traffic.
7. **`serverPort: 0`** disables the metrics HTTP server and per-IP statistics maps entirely — the right choice for port-scan-exposed gateways with huge route counts; alerts degrade to route start/stop events only.

## Limitations

- Single machine, loopback network; absolute latency numbers are inflated by the deliberate churn storm (1000 simultaneous full handshakes against a 1200-connection pool) and should be read as relative comparisons.
- v7.0.0 used single-threaded Python backends, which throttled every cell (raw → raw: 4.8–5.1k hs/s there vs 13k here); compare engines within a version, not across versions.
- `req p95` is not reported in the main table because request latency in this setup is dominated by queueing behind the handshake storm; the heap/carrier tables show where it matters.
- Release avx2 (x86-64-v3) build tested; other release targets (sse42, generic, avx512, armv80/81) use the same engine code with different instruction sets.

---
_Run date: 2027-01-02. Raw results: `/tmp/ratatoskr-bench/results/{default,sweep}/` (12 matrix cells + 19 tuning cells)._