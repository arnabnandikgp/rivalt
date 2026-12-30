import PlaceReplace

/-! Compare only the requested row under its supplied page header.
Address derivation, witness consumption and portfolio admission are separate. -/
open LeanSVM Program

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (index::id::create::revision::generation::reserved::bytes) :=
        line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad selector")
    let data := (bytes.map UInt8.ofNat).toArray
    if index >= 16 || data.size != 499 then throw (IO.userError "bad row")
    let startAt := 109+index*390
    let s := { SvmState.empty with mem := fun ptr =>
      let j := (ptr-4096).toNat
      if j < 109 then data[j]?.getD 0
      else if startAt ≤ j && j < startAt+390 then data[109+(j-startAt)]?.getD 0
      else 0 }
    match PackedPick.pick 4096 (UInt64.ofNat index) (UInt64.ofNat id) (create == 1) s with
    | .err e _ => IO.println s!"error {e}"
    | .ok p t =>
      if p == 0 then IO.println "create"
      else
        let atByte := p.toNat-4096-startAt
        match PlaceReplace.available p (UInt64.ofNat revision) (UInt64.ofNat generation)
            (UInt64.ofNat reserved) t with
        | .err e _ => IO.println s!"row {atByte} refuse {e}"
        | .ok out _ => IO.println s!"row {atByte} left {out}"
