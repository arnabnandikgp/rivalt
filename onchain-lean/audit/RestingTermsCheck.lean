import RestingTerms
open LeanSVM Program.RestingTerms
def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (n::qty::explicit::bytes) := line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad fixture")
    let data := (bytes.map UInt8.ofNat).toArray
    let s := { SvmState.empty with mem := fun ptr => data[ptr.toNat]?.getD 0 }
    match candidates 0 (UInt64.ofNat n) (UInt64.ofNat qty) (explicit == 1) s with
    | .ok _ _ => IO.println "1"
    | .err _ _ => IO.println "0"
