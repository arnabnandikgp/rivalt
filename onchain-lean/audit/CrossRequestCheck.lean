import CrossRequest

/-! Original instruction and account bytes, plus the runtime address reply. -/
open LeanSVM Program

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (slot::now::bump::bytes) :=
        line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad individual order")
    let data := (bytes.map UInt8.ofNat).toArray
    if data.size < 2793 then throw (IO.userError "short account data")
    let base : Ptr := 4096
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => data[(ptr-base).toNat]?.getD 0 }
    let read := CrossRequest.check (base+2793) (UInt64.ofNat (data.size-2793))
      (base+2403) (base+32) (base+64) (base+96) (base+128) (base+204) base
      (base+287) (base+1985) (base+2109) (base+2352)
      (UInt64.ofNat slot) (UInt64.ofNat now) (UInt8.ofNat bump)
    match read s with
    | .err _ _ => IO.println "refuse"
    | .ok remaining _ => IO.println s!"remaining {remaining}"
