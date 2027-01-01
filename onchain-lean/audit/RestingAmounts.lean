import RestingCalc

/-! Read one initialized financial order per line. No authorization,
slot writes, or execution prices are supplied by this arithmetic test. -/
open LeanSVM Program.RestingCalc

def predict (xs : List UInt64) : Except String String := do
  let [cancel,generation,current,rev,expected,placed,initial,remaining,risk,fee,qty,charge,
      total,partialOK] := xs | throw "expected fourteen unsigned values"
  if placed > 100000000 || remaining == 0 || remaining > placed || risk > initial then
    throw "not an initialized order"
  let result := if cancel == 1 then release rev expected risk fee total else
    applyFill generation current rev expected placed initial remaining risk fee qty charge total
      (partialOK == 1)
  match result SvmState.empty with
  | .err _ _ => return "refuse"
  | .ok aggregate _ =>
    let left := if cancel == 1 then 0 else remaining-qty
    let rest := if left == 0 then 0 else fee-charge
    let kept := share initial left placed
    return s!"{rev+1} {left} {kept} {rest} {aggregate}"

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let some xs := (line.trimAscii.toString.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid unsigned decimal")
    if xs.any (· ≥ 2^64) then throw (IO.userError "outside u64")
    match predict (xs.map UInt64.ofNat) with
    | .ok result => IO.println result
    | .error e => throw (IO.userError e)
