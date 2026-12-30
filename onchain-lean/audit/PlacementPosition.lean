import PlacePosition

/-! Run the position reader separately, then bind it to the signed terms.
No expected generation or decision is provided to the executable. -/
open LeanSVM Program

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (form::slot::now::bytes) :=
        line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad placement inputs")
    let packed := form == 1
    let data := (bytes.map UInt8.ofNat).toArray
    if data.size < 2477+152 then throw (IO.userError "short placement")
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => data[(ptr-4096).toNat]?.getD 0 }
    let base : Ptr := 4096
    let listing := base+172
    let ma := base+255
    let record := base+1953
    let ix := base+2477
    let lookup := if packed then
        PlacePosition.isolated (base+32) (base+64) (base+2320) record listing
      else PlacePosition.cross (base+32) ma record listing
    let found := match lookup s with
      | .ok gen _ => toString gen
      | .err _ _ => "-"
    let decide := PlacePosition.check ix (base+96) listing base ma record (base+2077)
      (UInt64.ofNat slot) (UInt64.ofNat now) packed lookup
    match decide s with
    | .ok _ _ => IO.println s!"{found} accept"
    | .err _ _ => IO.println s!"{found} refuse"
