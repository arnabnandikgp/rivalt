"""Plot measured results from the offline qualification summary."""

import json
from pathlib import Path
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import PercentFormatter

here = Path(__file__).resolve().parent
summary = json.loads((here / "results/summary.json").read_text())
fig, (left, right) = plt.subplots(
    1, 2, figsize=(11, 4.7), layout="constrained", width_ratios=(1, 1.15)
)
for mode, title, color in [
    ("depth", "Depth rank", "#677483"),
    ("financial", "Financial samples", "#006c83"),
    ("alternatives", "Financial samples + alternatives", "#b25c27"),
]:
    data = sorted(
        (
            r
            for r in summary["discovery"]
            if r["mode"] == mode and r["drift"] and isinstance(r["n"], int)
        ),
        key=lambda r: r["n"],
    )
    left.plot(
        [str(r["n"]) for r in data],
        [r["landed"] / r["full"] for r in data],
        marker="o",
        label=title,
        color=color,
    )
left.set(
    ylim=(0, 1.04),
    xlabel="Registered makers",
    ylabel="Completed / independently feasible",
    title="SDK discovery after synthetic quote drift",
)
left.yaxis.set_major_formatter(PercentFormatter(1))
left.legend(loc="lower right", fontsize=8)
labels = []
values = []
edges = []
colors = []
for bank, group, label in [
    ("control-final", "matched two legs", "Release explicit, two legs"),
    ("research-final", "matched two legs", "Research menu, two legs"),
    ("research-final", "route R025 batched", "Mixed batch, two quote sizes"),
    ("research-final", "route R025 scalar", "Mixed scalar, two quote sizes"),
]:
    s = summary[bank]["groups"][group]["cu"]
    labels.append(f"{label}  (n={s['n']})")
    values.append(s["median"] / 1000)
    edges.append((s["p95"] - s["median"]) / 1000)
    colors.append("#677483" if bank == "control-final" else "#006c83")
right.barh(labels, values, color=colors, height=0.57)
right.errorbar(
    values,
    labels,
    xerr=[[0] * len(edges), edges],
    fmt="none",
    ecolor="#28333d",
    capsize=3,
)
right.axvline(400, color="#b25c27", linestyle="--", linewidth=1)
right.invert_yaxis()
right.set(
    xlabel="Complete-fill CU (thousands), median to p95",
    title="Finalized native Agave transactions",
)
for ax in (left, right):
    ax.spines[["right", "top"]].set_visible(False)
fig.savefig(here / "results/qualification.png", dpi=180)
