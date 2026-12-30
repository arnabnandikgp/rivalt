import RouteCheck

/-! Unsigned component comparisons. The first 672 bytes are fixed bank inputs.
The rest contains the complete instruction including trailing data. -/
open LeanSVM Program

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (packed::slot::now::gen::bytes) := line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad fixture")
    let data := (bytes.map UInt8.ofNat).toArray
    if data.size < 672 then throw (IO.userError "short inputs")
    let s := { SvmState.empty with mem := fun ptr => data[ptr.toNat]?.getD 0 }
    let len := UInt64.ofNat (data.size-672)
    match PlaceWire.decode 672 len (packed == 1) s with
    | .err _ _ => IO.println "format"
    | .ok pos _ =>
      let value := s.readU64 pos
      let id := if packed == 1 then s.readU64 (pos+8) else 0
      match PlaceWire.conditions 672 s with
      | .err e _ => IO.println s!"terms {e}"
      | .ok _ _ =>
        match RouteCheck.verify 700 0 76 122 154 304 428
            (UInt64.ofNat gen) (UInt64.ofNat slot) (UInt64.ofNat now) s with
        | .err e _ => IO.println s!"route {e}"
        | .ok _ _ => IO.println s!"ok {value} {id}"
