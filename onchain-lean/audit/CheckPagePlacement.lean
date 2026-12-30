import PlacementExtras

/-! A witness sees the original serialized extra accounts. The placement
reader sees a fixed projection supplied after position selection. -/
open LeanSVM Program

def expand (n : Nat) (bytes : List Nat) : IO (Array UInt8 × List Nat) := do
  let mut acc := #[]
  let mut remaining := bytes
  for _ in [:n] do
    let length::rest := remaining | throw (IO.userError "missing account")
    if length > 16384 || rest.length < 88+length then throw (IO.userError "bad account size")
    acc := acc ++ ((rest.take (88+length)).map UInt8.ofNat).toArray
    acc := acc ++ Array.replicate (10248+(8-length%8)%8) (0 : UInt8)
    remaining := rest.drop (88+length)
  return (acc,remaining)

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (form::a::b::c::bytes) :=
        line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad packed inputs")
    let (accounts, rest) ← expand (if form == 0 then a else 0) bytes
    let data := (rest.map UInt8.ofNat).toArray
    let first : Ptr := 0x400000000
    let base := first+2097152
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => if ptr < base then accounts[(ptr-first).toNat]?.getD 0
        else data[(ptr-base).toNat]?.getD 0 }
    if form == 0 then
      if data.size < 1886 then throw (IO.userError "missing parent or record")
      let run := PageOrderRequest.witness (base+1886) (UInt64.ofNat (data.size-1886))
        (base+64) first (UInt64.ofNat a) base (base+32) (UInt64.ofNat b)
      match run s with
      | .err _ _ => IO.println "refuse"
      | .ok mask _ =>
        match PlacementExtras.consume first (UInt64.ofNat a) (base+1762) (base+32) mask s with
        | .err _ _ => IO.println s!"used {mask} missing"
        | .ok final _ => IO.println s!"used {mask} {final}"
    else
      if data.size < 8941 then throw (IO.userError "short placement")
      let run := PageOrderRequest.check (base+8941) (UInt64.ofNat (data.size-8941))
        (base+2592) (base+32) (base+64) (base+2435) (base+96) (base+128)
        (base+160) (base+236) base (base+319) (base+2017) (base+2141) (base+2384)
        (UInt64.ofNat a) (UInt64.ofNat b) (UInt8.ofNat c)
      match run s with
      | .err _ _ => IO.println "refuse"
      | .ok left _ => IO.println s!"remaining {left}"
