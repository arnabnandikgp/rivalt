import PlaceNotify

/-! Unsigned row and event controls, with a prefilled destination and
guard bytes on each side. The executable receives no expected outputs. -/
open LeanSVM Program

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (packed::index::id::gen::rev::risk::total::bump::bytes) :=
        line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad placement")
    let page := packed == 1
    let size := if page then 6349 else 390
    let data := (bytes.map UInt8.ofNat).toArray
    if data.size < 128+size || index >= 16 then throw (IO.userError "bad bank")
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => data[(ptr-4096).toNat]?.getD 0 }
    let p : Ptr := 4096+112
    let dest := if page then p+109+390*UInt64.ofNat index else p
    let ix := p+UInt64.ofNat size+16
    let save : SolanaM Unit := do
      if page then PlaceRow.mark p (UInt64.ofNat index) true
      PlaceNotify.persist dest ix 4096 4128 4160 (UInt64.ofNat id) (UInt64.ofNat gen)
        (UInt64.ofNat rev) (UInt64.ofNat risk) (UInt64.ofNat total) (UInt8.ofNat bump) page
    match save s with
    | .err e _ => throw (IO.userError s!"save error {e}")
    | .ok _ t =>
      let out := (List.range data.size).map fun i => t.mem (4096+UInt64.ofNat i)
      IO.println (LogData.encode out)
      let [event] := t.logs | throw (IO.userError "event count")
      IO.println event
