import PlacementCostCash

/-! One flat market, no other portfolio rows. The only monetary input
besides account bytes is the balance returned by the Lean prior-order
reader. Prices and quantities come from the risk entry and instruction. -/
open Venue Program

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let some (packed::remaining::words) :=
        line.trimAscii.toString.splitOn " " |>.mapM String.toNat?
      | throw (IO.userError "bad quote inputs")
    let data := words.map UInt8.ofNat
    let size := if packed == 1 then 157 else 1698
    let risk := data.take 243
    let margin := (data.drop 243).take size
    let msg := data.drop (243+size)
    if msg.length < 152 then throw (IO.userError "bad order")
    let cash := Wire.read margin (if packed == 1 then 45 else 83) 8
    let position := if packed == 1 then 57 else 158
    if (packed == 1 || Wire.read margin 150 4 > 0) &&
        (margin.drop position |>.take 72).any (· != 0) then
      throw (IO.userError "nonflat placement requires a full portfolio")
    let row : Portfolio.Row := ⟨UInt32.ofNat (Wire.read risk 75 4),⟨0,0,0,0,0⟩,
      RiskWire.signed risk 135 16 * Portfolio.quantum,RiskWire.signed risk 181 16,
      Wire.read risk 177 2,Wire.read risk 179 2⟩
    let image := (risk ++ msg).toArray
    let s := { LeanSVM.SvmState.empty with
      stackSp := 4096
      mem := fun ptr => image[(ptr-4096).toNat]?.getD 0 }
    if cash >= 2^64 || remaining >= 2^64 then throw (IO.userError "out of range")
    let computed := PlacementCost.flat 4080 (4096+243) 4096 (UInt64.ofNat cash)
      (UInt64.ofNat remaining) s
    let expected := PlacementCharge.quote msg cash remaining [] [] row (Wire.read risk 213 1 != 0)
    match computed, expected with
    | .err 6012 _, none => IO.println "refuse"
    | .ok total _, some (charge,next) =>
      let amount : Int := (total.toNat : Int) - remaining - Wire.read msg 84 8
      if amount != charge || (total.toNat : Int) != next then
        throw (IO.userError "machine and integer amounts differ")
      IO.println s!"{amount} {total}"
    | _, _ => throw (IO.userError "machine and integer admission differ")
