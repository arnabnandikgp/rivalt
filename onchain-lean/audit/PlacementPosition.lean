import TradeSnapshot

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
    if data.size < 294 then throw (IO.userError "short snapshot")
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => data[(ptr-4096).toNat]?.getD 0 }
    let base : Ptr := 4096
    let height := UInt64.ofNat slot
    let clock := UInt64.ofNat now
    if form == 2 then
      match TradeSnapshot.verify base (base+51) height clock s with
      | .ok _ _ => IO.println "0"
      | .err code _ => IO.println (toString code)
      continue
    if data.size < 2528+152 then throw (IO.userError "short placement")
    let listing := base+172
    let ma := base+255
    let record := base+1953
    let ix := base+2528
    let lookup := if packed then
        PlacePosition.isolated (base+32) (base+64) (base+2320) record listing
      else PlacePosition.cross (base+32) ma record listing
    let found := match lookup s with
      | .ok gen _ => toString gen
      | .err _ _ => "-"
    let judge := PlacePosition.check ix (base+96) listing base ma record (base+2077)
      height clock packed
    let verdict (op : SolanaM Ptr) := match judge op s with
      | .ok _ _ => "accept"
      | .err _ _ => "refuse"
    let full := TradeSnapshot.verify (base+2477) (base+2077) height clock >>= fun _ => lookup
    IO.println s!"{found} {verdict lookup} {verdict full}"
