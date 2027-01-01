"""Build the exact local import closure reviewed by CheckOwner in a fresh directory."""
import argparse
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
from graphlib import TopologicalSorter
from pathlib import Path
import re
import subprocess

HERE = Path(__file__).resolve().parent


def dependencies(root):
    graph = {}
    todo = ["ProgramProofs"]
    while todo:
        name = todo.pop()
        if name in graph:
            continue
        deps = []
        for line in (root / f"{name}.lean").read_text().splitlines():
            if not line.startswith("import "):
                continue
            dep = line[7:].strip()
            if dep == "Lean" or dep.startswith(("LeanSVM.", "Venue.")):
                continue
            if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", dep):
                raise ValueError(f"Unexpected import in {name}: {line}")
            deps.append(dep)
        graph[name] = deps
        todo.extend(deps)

    audit, boundary, _ = (root / "CheckOwner.lean").read_text().partition("unless modules.contains mod do continue")
    if not boundary:
        raise ValueError("Missing audit module check")
    # Each literal must participate in the actual lookup, exactly once.
    groups = re.findall(r"^private def (reviewedModules\d+) : List Name :=", audit, re.M)
    index = re.search(r"let modules : Std.HashSet Name := Std.HashSet.ofList \(([^)]*)\)", audit)
    if not groups or not index or [x.strip() for x in index[1].split("++")] != groups:
        raise ValueError("Audit module groups disagree with lookup")
    names = re.findall(r"`(\w+)", audit)
    if len(names) != len(set(names)):
        raise ValueError("Duplicate audit module")
    if diff := set(graph) ^ (set(names) | {"ProgramProofs"}):
        raise ValueError(f"ProgramProofs and CheckOwner disagree: {sorted(diff)}")
    return graph


def schedule(graph, workers, build):
    order = TopologicalSorter(graph)
    order.prepare()
    with ThreadPoolExecutor(max_workers=workers) as pool:
        pending = {}
        ready = []
        while order.is_active():
            ready.extend(order.get_ready())
            while ready and len(pending) < workers:
                name = ready.pop()
                pending[pool.submit(build, name)] = name
            done, _ = wait(pending, return_when=FIRST_COMPLETED)
            for task in done:
                task.result()
                order.done(pending.pop(task))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs", type=int, choices=range(1, 5), default=1)
    parser.add_argument("output", type=Path, nargs="?")
    args = parser.parse_args()
    graph = dependencies(HERE)
    if args.output is None:
        TopologicalSorter(graph).prepare()
        print(f"Checked {len(graph)} imports and audit membership. No proofs run.")
        return
    if any(args.output.iterdir()):
        raise ValueError("Expected an empty build directory")

    def compile_module(name):
        print(f"Building {name}", flush=True)
        subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true",
                        "-R", HERE, "-o", args.output / f"{name}.olean",
                        HERE / f"{name}.lean"], check=True)

    schedule(graph, args.jobs, compile_module)
    print(f"Built {len(graph)} modules with {args.jobs} worker(s).")


if __name__ == "__main__":
    main()
