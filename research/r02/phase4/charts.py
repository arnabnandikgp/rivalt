"""Render the paired width/leg sweep and the screened native planning frontier."""

import json
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

RESULTS = Path(__file__).resolve().parent / "results"
nested = json.loads((RESULTS / "nested.json").read_text())
report = json.loads((RESULTS / "benchmark.json").read_text())
fig, (left, right) = plt.subplots(1, 2, figsize=(11.8, 4.8), layout="constrained")
colors = ["#687681", "#39759a", "#17745f", "#943d60"]
widths = [2, 3, 4, 6, 8]
for k, color in enumerate(colors, 1):
    series = []
    for w in widths:
        values = [r[-1] for r in nested if r[1] >= 8 and r[4:6] == [w, k]]
        if values:
            assert len(values) == 104
            series.append((w, sum(x is not None for x in values)))
    left.plot(
        *zip(*series),
        marker="o",
        lw=2,
        color=color,
        label=f"{k} leg" + ("s" if k > 1 else ""),
    )
left.set(
    xticks=widths,
    xlabel="Nominated makers",
    ylabel="Feasible orders out of 104",
    title="Exact routing with nested shortlists",
    ylim=(0, 106),
)
left.legend(frameon=False, ncol=2, loc="lower right")
for r in report["timed_candidates"]:
    x, y = r["median_planning_cu"] / 1000, r["global_joint_5bps"]
    right.scatter(x, y, s=35, color="#bbb8b0", zorder=2)
front = sorted(report["timed_frontier"], key=lambda x: x["median_planning_cu"])
right.plot(
    [v["median_planning_cu"] / 1000 for v in front],
    [v["global_joint_5bps"] for v in front],
    color="#17745f",
    marker="o",
    lw=1.8,
)
for r in front:
    right.annotate(
        r["profile"],
        (r["median_planning_cu"] / 1000, r["global_joint_5bps"]),
        xytext=(3, 7),
        textcoords="offset points",
        size=9,
    )
right.axvline(400, color="#a77938", ls="--", lw=1)
right.set(
    xlabel="Native median planning cost (thousand CU)",
    ylabel="Orders within 5 bps of market optimum (of 101)",
    title="Quality and cost of signed menus",
    ylim=(0, 64),
    xlim=(220, 610),
)
for ax in (left, right):
    ax.grid(axis="y", alpha=0.23)
    ax.spines[["top", "right"]].set_visible(False)
fig.savefig(RESULTS / "routing-tradeoffs.png", dpi=170)
