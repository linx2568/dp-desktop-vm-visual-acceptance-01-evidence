# ANOMALIES — DP-SHADOW-FILL-FIDELITY-ACCEPT-01

Audit run: 2026-12-15T07:32:52Z
Run: 20261214-225644-48cd59c652e4; binary 91ac0ee31a84e82354ab1a10293742977c8f8ffe33a0f7ad87f6114465782dcc

## Summary by code

| Code | Severity | Count | Meaning |
|---|---|---|---|
| CROSSED_BOOK | C | 1 | |
| GENMISMATCH@10000 | B | 10 | |
| GENMISMATCH@3000 | B | 1 | |
| ONESIDED@10000 | B | 4 | |
| PENDING_LEDGER | P | 2 | |
| STALE@1000 | B | 1 | |
| STALE@3000 | B | 5 | |

## Per-record detail

| Severity | Track | Code | Detail |
|---|---|---|---|
| C | btc-updown-5m-1797302400|1797302400000|1000ms | CROSSED_BOOK | offset=3000 bid=0.89 > ask=0.86 spread=-0.03 |
| B | btc-updown-5m-1797293100|1797293100000|1000ms | GENMISMATCH@10000 | gen=42 T0gen=41 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797293100|1797293100000|250ms | GENMISMATCH@10000 | gen=42 T0gen=41 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797305700|1797305700000|1000ms | GENMISMATCH@10000 | gen=167 T0gen=166 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797305700|1797305700000|250ms | GENMISMATCH@10000 | gen=167 T0gen=166 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797306000|1797306000000|1000ms | GENMISMATCH@10000 | gen=171 T0gen=170 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797306000|1797306000000|250ms | GENMISMATCH@10000 | gen=171 T0gen=170 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797307800|1797307800000|1000ms | GENMISMATCH@10000 | gen=190 T0gen=189 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797307800|1797307800000|250ms | GENMISMATCH@10000 | gen=190 T0gen=189 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797310500|1797310500000|1000ms | GENMISMATCH@10000 | gen=215 T0gen=214 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797310500|1797310500000|250ms | GENMISMATCH@10000 | gen=215 T0gen=214 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797306000|1797306000000|1000ms | GENMISMATCH@3000 | gen=171 T0gen=170 reason=book generation differs from T0 generation |
| B | btc-updown-5m-1797305700|1797305700000|1000ms | ONESIDED@10000 | one-sided book at offset=10000 bid=0.99 ask= status=GENERATION_MISMATCH |
| B | btc-updown-5m-1797305700|1797305700000|250ms | ONESIDED@10000 | one-sided book at offset=10000 bid=0.99 ask= status=GENERATION_MISMATCH |
| B | btc-updown-5m-1797310500|1797310500000|1000ms | ONESIDED@10000 | one-sided book at offset=10000 bid=0.99 ask= status=GENERATION_MISMATCH |
| B | btc-updown-5m-1797310500|1797310500000|250ms | ONESIDED@10000 | one-sided book at offset=10000 bid=0.99 ask= status=GENERATION_MISMATCH |
| P | btc-updown-5m-1797318900|1797318900000|1000ms | PENDING_LEDGER | observation chain present but no settled trade record/evidence yet |
| P | btc-updown-5m-1797318900|1797318900000|250ms | PENDING_LEDGER | observation chain present but no settled trade record/evidence yet |
| B | btc-updown-5m-1797306000|1797306000000|1000ms | STALE@1000 | stale book age= quality=Blind reason=book stale or blind at sample time |
| B | btc-updown-5m-1797293100|1797293100000|1000ms | STALE@3000 | stale book age= quality=Blind reason=book stale or blind at sample time |
| B | btc-updown-5m-1797293100|1797293100000|250ms | STALE@3000 | stale book age= quality=Blind reason=book stale or blind at sample time |
| B | btc-updown-5m-1797305700|1797305700000|1000ms | STALE@3000 | stale book age= quality=Blind reason=book stale or blind at sample time |
| B | btc-updown-5m-1797305700|1797305700000|250ms | STALE@3000 | stale book age= quality=Blind reason=book stale or blind at sample time |
| B | btc-updown-5m-1797306000|1797306000000|250ms | STALE@3000 | stale book age= quality=Blind reason=book stale or blind at sample time |

## Notes

- GENERATION_MISMATCH / STALE records are downgraded observations, correctly flagged by the engine; they are not read as a continuous same-generation book.
- No C-class identity, money, T0 provenance, spread-arithmetic or label error other than the single crossed-book record below.
- Missing points were left missing; none were interpolated or backfilled.
- PENDING (P) chains: observation sidecar written, but the settled trade record / ExecutionEvidence ledger row had not been written at audit snapshot. T0 provenance cannot be checked against evidence; these are excluded from A/B/C/D grading.

