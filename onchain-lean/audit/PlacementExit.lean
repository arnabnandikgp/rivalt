import PlacementExtras

/-! Project only the observed clock-independent fields of placement completion.
The whole supplied projection is returned to check both the changes and frame. -/
open LeanSVM Program

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (packed::count::used::items) := line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "missing completion inputs")
    let data := (items.map UInt8.ofNat).toArray
    if data.size != 233 then throw (IO.userError "bad projection")
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => data[(ptr-4096).toNat]?.getD 0 }
    if count > 64 then throw (IO.userError "excess accounts")
    let complete := PlacementExtras.complete (UInt64.ofNat count) (UInt64.ofNat used)
    let (code, t) := match PlaceExit.finish 4096 4205 (packed == 1) complete s with
      | .ok _ t => (0, t)
      | .err n t => (n, t)
    IO.println code
    IO.println (LogData.encode ((List.range 233).map fun i => t.mem (4096+UInt64.ofNat i)))
    IO.println (String.intercalate "|" t.logs)
