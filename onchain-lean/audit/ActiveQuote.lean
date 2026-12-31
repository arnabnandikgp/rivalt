import PlacementLocal
import PlacementPricing

/-! Original account bytes, instruction and sibling amount from the prior
order reader. Compare the direct single-market pricing stage against the
integer specification, including refusals from the position preview. -/
open LeanSVM Venue Program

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
    if msg.length < 152 || remaining >= 2^64 then throw (IO.userError "bad order")
    let cash := Wire.read margin (if packed == 1 then 45 else 83) 8
    let slot := if packed == 1 then margin.drop 53 else if Wire.read margin 150 4 == 0 then
        Wire.encode 4 (Wire.read msg 63 4) ++ List.replicate 92 (0 : UInt8)
      else margin.drop 154
    let row : Portfolio.Row := ⟨UInt32.ofNat (Wire.read slot 0 4),
      ⟨RiskWire.signed slot 4 8, RiskWire.signed slot 12 16, RiskWire.signed slot 44 16,
        RiskWire.signed slot 60 16, RiskWire.signed slot 28 16⟩,
      RiskWire.signed risk 135 16 * Portfolio.quantum, RiskWire.signed risk 181 16,
      Wire.read risk 177 2, Wire.read risk 179 2⟩
    let image := (risk ++ slot.take 96 ++ msg).toArray
    let s := { SvmState.empty with
      stackSp := 4096
      mem := fun ptr => image[(ptr-4096).toNat]?.getD 165 }
    let computed := PlacementFlat.wire (4096+243) (4096+339) 4096 (UInt64.ofNat cash)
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
