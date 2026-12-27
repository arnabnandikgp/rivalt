"""Supply local proof steps to the C12 generator's final C14 module.

Every declaration and every executable term stays as generated. Write a
separate file. Stop if the generator emits anything other than the known sites.
"""
from pathlib import Path
import sys


def complete(source: str) -> str:
    for name, function in [(5, "choose"), (17, "insert")]:
        heading = f"theorem meaningFn{name}_source : meaningFn{name} = _root_.Pilot.Fill.{function} := by"
        if source.count(heading) != 1:
            raise ValueError(f"unexpected {function} statement")
        start = source.index(heading)
        end = source.index("\n\n", start)
        proof = source[start:end]
        step = f"  svm_same [meaningFn{name},"
        if proof.count(step) != 1:
            raise ValueError(f"unexpected {function} tactic")
        if name == 5:
            # The all-in bound's second operand is zero.
            old = "[meaningFn6_source] []"
            if proof.count(old) != 1:
                raise ValueError("unexpected ask dependencies")
            updated = proof.replace(old, "[meaningFn6_source, UInt64.sub_zero] []")
        else:
            # Specialize the long/short branch before combining the computed cell addresses.
            updated = proof.replace(step, """  by_cases h : a4 = 1 <;>
    simp only [meaningFn17, meaningBlk314, meaningBlk324, meaningBlk323, meaningBlk322, meaningBlk321,
      meaningBlk320, meaningBlk325, Pilot.Fill.insert, beq_iff_eq, h, ↓reduceIte] <;>
    svm_same [meaningFn17,""")
        source = source[:start] + updated + source[end:]
    # During elaboration compare the two liftStep applications directly.
    # Expanding the event code inside the action exceeds the recursion limit.
    # The local attribute has no effect on the kernel or subsequent sections.
    start = "theorem meaningFn14_sound :"
    stop = "theorem meaningFn0_sound :"
    if source.count(start) != 1 or source.count(stop) != 1 or source.index(start) >= source.index(stop):
        raise ValueError("unexpected event soundness proofs")
    source = source.replace(start, "section\nattribute [local irreducible] LeanSVM.Compiler.Meaning.liftStep\n\n" + start)
    return source.replace(stop, "end\n\n" + stop)


if __name__ == "__main__":
    original, target = map(Path, sys.argv[1:])
    with target.open("x") as output:
        output.write(complete(original.read_text()))
