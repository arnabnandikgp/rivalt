# Successive recoveries

The experiment stores four history records and four pairs of quotas per page. An inactive page can trail by four generations. A fifth commitment needs the oldest record's entire population to have applied that generation. Each page advances consecutively. A page normalized for G1 can therefore replay G2 through G5 after the old slot is reused. Market and page counters are separate from the ring index.

## Signed cases

* **Two cuts at scale.** In the fully varied 25,000-row book both commitments landed before any page had materialized G1. Physical catch-up then reconstructed each generation in reverse page submission order. Every page still applied G1 before G2.
* **Three pending cuts.** In a 500-row book a subset of long positions started with 86 atoms per lot before fixture adjustments. At marks 70, 24 and 4 the bank reduced 365, 86 and 33 opposing lots. Three generations committed with no intermediate projection.
* **Bounded history.** A different 500-row book contained five long cash levels, 12, 27, 42, 57 and 72. The marks 80, 65, 50, 35 and 20 each removed 50 distressed long lots and 50 opposing lots. The fifth decision initially failed with 14016 and preserved root state. Applying G1 to all 13 pages allowed G5 to reuse its slot. The final four generations then normalized in order.

| Five-cut control | G1 | G2 | G3 | G4 | G5 |
|---|---:|---:|---:|---:|---:|
| Outstanding prior generations at review | 0 | 1 | 2 | 3 | 4 |
| Full scan CU | 1,023,948 | 2,464,392 | 3,803,734 | 5,041,526 | 6,177,768 |

The five cuts change the book as well as replay depth. This series demonstrates growing work. The [two-cut timing control](NORMALIZATION.md) isolates the price of one outstanding generation on identical inputs.

Storage is bounded by introducing a condition on progress. An unavailable or unserviceable page can eventually block the market. A production system needs an enforceable maintenance process, earlier warning when capacity is low and evidence that inactive pages can be advanced without account-owner cooperation. Compressing history into a common factor would still have to preserve individual funding, exposure, prior locks and rounding.
