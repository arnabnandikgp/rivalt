"""Cross-check the Lean host policy against clearing IDs and Python digest bytes.

Run with LEAN_PATH pointing at the built program proofs. This is a host test.
It neither executes sBPF nor supplies a digest to an on-chain instruction.
"""

from hashlib import sha256
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
LENGTHS = (46, 55, 56, 63, 64, 65, 127, 128, 2048)


def clearing_id(source, name):
    match = re.search(rf'const {name}: Address =\s*Address::from_str_const\("(\w+)"\)', source)
    if not match:
        raise ValueError(f"Missing {name} in makers.rs")
    address = match[1]
    number = 0
    for digit in address:
        number = 58 * number + ALPHABET.index(digit)
    raw = bytes(len(address) - len(address.lstrip("1"))) + number.to_bytes(
        (number.bit_length() + 7) // 8, "big"
    )
    if len(raw) != 32:
        raise ValueError(f"Invalid address for {name}")
    return int.from_bytes(raw, "little")


CASES = """import ProducerRule
open Venue Wire CashWire CashAccounts Program.ProducerRule

def sample (maker : Key) (n : Nat) (expected : Key) : Bool :=
  let a : Raw := ⟨⟨maker,upgradeable,false⟩,false,true,[2,0,0,0] ++ encode 32 987⟩
  let b : Raw := ⟨⟨987,upgradeable,false⟩,false,false,[3,0,0,0] ++ List.replicate (n-4) 9⟩
  let changed := {b with data := [3,0,0,0,10] ++ List.replicate (n-5) 9}
  (Program.ProducerRule.check a b expected == none) &&
  (Program.ProducerRule.check a changed expected == some 6015) &&
  (Program.ProducerRule.check a {b with data := b.data.take 45} expected == some 6014) &&
  (Program.ProducerRule.check {a with executable := false} b expected == some 6014) &&
  (Program.ProducerRule.check a {b with account := {b.account with key := 988}} expected == some 6014)
"""


def main():
    source = (ROOT / "programs/clearing/src/makers.rs").read_text()
    lines = [CASES]
    for rust, lean in (("MAKER_A", "first"), ("MAKER_B", "second"), ("LOADER", "upgradeable")):
        lines.append(f"#guard {lean} == {clearing_id(source, rust)}")
    for n in LENGTHS:
        data = bytes([3, 0, 0, 0]) + bytes([9]) * (n - 4)
        expected = int.from_bytes(sha256(data).digest(), "little")
        for maker in ("first", "second"):
            lines.append(f"#guard sample {maker} {n} {expected}")
    with TemporaryDirectory() as tmp:
        path = Path(tmp) / "ProducerSamples.lean"
        path.write_text("\n".join(lines) + "\n")
        subprocess.run(["lean", "-DautoImplicit=false", "-DwarningAsError=true", path], check=True)
    print(f"Matched three addresses, {2 * len(LENGTHS)} host approvals and {8 * len(LENGTHS)} refusals.")


if __name__ == "__main__":
    main()
