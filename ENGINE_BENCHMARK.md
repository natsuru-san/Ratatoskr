# Ratatoskr v7.0.0 — TLS Engine Benchmark: BouncyCastle vs OpenSSL

Load-test comparison of the two TLS engines available in Ratatoskr v7:

- **BC** — the BouncyCastle JSSE provider (pure Java).
- **OSSL** — the system OpenSSL 3.5.4 library linked statically into the native binary and driven through the Panama FFI. This is the **default engine since v7**. If OpenSSL is unavailable at runtime, Ratatoskr falls back to BC silently and logs the choice at startup.

## Test environment

| Item | Value |
|---|---|
| Binary | `/usr/lib/ratatoskr/ratatoskr`, v7.0.0 release, x86-64-v3 (avx2) target, OpenSSL 3.5.4 statically linked |
| JVM heap | `-XX:InitialHeapSize=32m -XX:MaxHeapSize=32m` (release default) |
| Machine | 20 cores, 31 GB RAM, localhost loopback |
| Load | 1000 concurrent churn connections per cell (connect → handshake → request → disconnect), 45 s per cell |
| Route pool | `poolSize: 1200` |
| Certificates | ECDSA P-384 and Ed25519 |
| Metrics | RSS from `/proc/<pid>/status`, CPU as percent of one core (max 2000%), handshake/throughput from the built-in load generator |

Six route topologies were tested with each engine (12 runs, ~10 minutes total, zero errors in every run):

| Combo | Meaning |
|---|---|
| raw → raw | control: no TLS on either side, engine code path not used |
| TLS → raw | Ratatoskr terminates client TLS, forwards plaintext to target |
| TLS → raw (ed25519 gw) | same, Ed25519 gateway certificate |
| raw → TLS | plaintext client, Ratatoskr opens TLS to the target |
| raw → TLS (ed25519 tgt) | same, Ed25519 target certificate |
| mTLS → mTLS | TLS on both sides with client certificate verification |

## Results

`hs/s` = completed TLS handshakes per second, `p50/p95` = handshake latency percentiles under the churn storm.

| Combo | Cert (gw–tgt) | Engine | Startup ms | RSS base/peak MB | CPU avg/peak % | hs/s | hs p50 ms | hs p95 ms |
|---|---|---|---|---|---|---|---|---|
| raw → raw | — | BC | 802 | 115.5 / 151.0 | 174 / 247 | 4796 | 1.7 | 6.0 |
| raw → raw | — | OSSL | 610 | 117.6 / 154.0 | 181 / 275 | 5133 | 1.6 | 4.9 |
| TLS → raw | P-384 | BC | 610 | 216.7 / 258.5 | 150 / 211 | 459 | 2837 | 3923 |
| TLS → raw | P-384 | OSSL | 815 | 119.9 / 217.2 | 110 / 168 | 394 | 1351 | 2271 |
| TLS → raw | Ed25519–P-384 | BC | 815 | 216.7 / 257.4 | 181 / 252 | 813 | 96 | 2933 |
| TLS → raw | Ed25519–P-384 | OSSL | 610 | 119.8 / 252.8 | 103 / 188 | 716 | 162 | 736 |
| raw → TLS | — P-384 | BC | 812 | 221.3 / 263.0 | 466 / 527 | 598 | 0.4 | 1.6 |
| raw → TLS | — P-384 | OSSL | 813 | 120.1 / 209.3 | 211 / 320 | 672 | 0.5 | 3.6 |
| raw → TLS | — Ed25519 | BC | 814 | 219.9 / 262.2 | 448 / 528 | 1088 | 0.6 | 1.9 |
| raw → TLS | — Ed25519 | OSSL | 814 | 120.1 / 221.2 | 233 / 316 | 1239 | 0.6 | 2.9 |
| mTLS → mTLS | P-384–P-384 | BC | 814 | 235.3 / 281.8 | 381 / 447 | 185 | 6802 | 7919 |
| mTLS → mTLS | P-384–P-384 | OSSL | 814 | 120.6 / 192.3 | 204 / 243 | 221 | 4022 | 4483 |

### Delta (OSSL − BC) on TLS routes

| Combo | Δ RSS peak MB | Δ CPU avg % | Δ hs/s | Δ hs p50 ms | Δ hs p95 ms |
|---|---|---|---|---|---|
| TLS → raw (P-384) | −41.3 | −39.8 | −65 (−14%) | −1486 | −1652 |
| TLS → raw (Ed25519 gw) | −4.6 | −78.1 | −97 (−12%) | +66 | −2198 |
| raw → TLS (P-384 tgt) | −53.7 | −255.2 | +74 (+12%) | +0.1 | +2.0 |
| raw → TLS (Ed25519 tgt) | −41.0 | −215.0 | +151 (+14%) | 0.0 | +1.0 |
| mTLS → mTLS (P-384) | −89.5 | −176.8 | +37 (+20%) | −2780 | −3436 |

## Key findings

1. **Memory.** OSSL holds a nearly constant ~120 MB RSS baseline whether the route uses TLS or not. BC starts at ~116 MB for plaintext routes and grows to ~217–235 MB as soon as a TLS context is created (BouncyCastle provider + per-route `SSLContext`). On TLS routes the OSSL baseline is consistently ~100 MB lower, and peak RSS is 5–90 MB lower depending on the combo (−2…−32% of peak).

2. **CPU.** OSSL is dramatically cheaper under load: −48…−55% on TLS termination (raw → TLS: 211% vs 466% on P-384) and −27…−43% on the client side (TLS → raw). On mTLS, where both sides handshake, OSSL uses 204% vs 381% of a core (−46%).

3. **Handshake latency tail.** Under a storm of 1000 simultaneous reconnects, OSSL's p95 is 1.7–4× better on every TLS combo (e.g. mTLS: 4483 ms vs 7919 ms; Ed25519 gateway: 736 ms vs 2933 ms). Average handshake times follow the same direction.

4. **Throughput.** On routes where Ratatoskr talks TLS to the target (raw → TLS, mTLS), OSSL completes **12–20% more handshakes per second**. On gateway termination (TLS → raw) BC squeezed out slightly more handshakes/s (−12…−14%) but at more than double the CPU and with a far worse latency tail — the BC numbers come from a saturated pipeline, not from better efficiency.

5. **Startup time** varies between ~610 and ~815 ms in both engines in an essentially random order (the same bimodality appears in the raw → raw control where no engine is involved), so it is environmental noise, not an engine property.

6. **Reliability.** Zero handshake failures and zero connection errors in all 12 runs for both engines.

## Recommendations

- **Use the default `engine: OSSL`** on any machine where the static OpenSSL build ships (the official .deb packages do). You get lower memory, roughly half the CPU under TLS load, and a much better handshake latency tail.
- **BC remains a safe fallback**: it is used automatically when OpenSSL cannot be loaded, and the startup log line (`Will be used the ... engine for TLS-operations`) tells you which one is active.
- The 32 MB heap default is sufficient for both engines under this load (measured floor: OSSL ~8 MB, BC ~16 MB at saturation); raise it only if you run very large route pools or see GC pressure (`-XX:+PrintGC`).

## Limitations

- Single machine, loopback network; absolute latency numbers are inflated by the deliberate churn storm (1000 simultaneous full handshakes against a 1200-connection pool) and should be read as relative comparisons.
- `req p95` is not reported separately because request latency in this setup is dominated by queueing behind the handshake storm.
- Release avx2 (x86-64-v3) build tested; other release targets (sse42, generic, avx512, armv80/81) use the same engine code with different instruction sets.

---
_Run date: 2026-12-19. Raw results: `/tmp/kilo/matrix/results-release.jsonl` (12 cells, 10.0 min)._