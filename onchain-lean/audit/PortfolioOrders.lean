import PlacementPreviewFold

/-! Unsigned pricing after row and direction validation. Preview mode
executes the proposed fill before pricing and reports the five fields.
Each test supplies a complete sorted portfolio. Run the same raw
readers as the pricing proof, with nonzero scratch and padding. -/
open LeanSVM Venue Program Portfolio

def bits (n : Int) (width : Nat) := Wire.encode width (n % (2^(8*width))).toNat

def image (x : Row) : List UInt8 :=
  Wire.encode 4 x.market.toNat ++ bits x.leg.q 8 ++ bits x.leg.basis 16 ++
    bits x.leg.checkpoint 16 ++ bits x.leg.trading 16 ++ bits x.leg.funding 16 ++
    List.replicate 20 165 ++ List.replicate 135 165 ++ bits (x.price/quantum) 16 ++
    List.replicate 26 165 ++ bits x.initial 2 ++ bits x.maintenance 2 ++ bits x.index 16 ++
    List.replicate 46 165

def parseRows (i : Nat) : List Int → Except String (List Row)
  | [] => .ok []
  | q::basis::trade::fund::cp::mark::idx::rate::rest => do
    let tail ← parseRows (i+1) rest
    return ⟨UInt32.ofNat i,⟨q,basis,trade,fund,cp⟩,mark*quantum,idx,rate,0⟩ :: tail
  | _ => .error "incomplete row"

def word (z : Int) := UInt64.ofNat z.toNat

def addresses (x : Row) : Ptr × Ptr :=
  let p := 4096 + UInt64.ofNat (339 * (x.market.toNat-1))
  (p,p+96)

def price (xs : List Int) (preview : Bool) : Except String String := do
  let cash::frac::held::qty::limit::fee::restrict::reduce::target::data := xs
    | throw "missing order"
  let rows ← parseRows 1 data
  let pre := rows.take target.toNat
  let x::post := rows.drop target.toNat | throw "missing selected position"
  if target < 0 || (pre ++ post).length > 15 || fee < 0 || fee >= 2^64 ||
      !PlacementPreview.dimensions rows cash frac held qty (limit*quantum) ||
      (!preview && !PlacementPreview.previewOK x qty (limit*quantum)) ||
      (reduce == 1 && (x.leg.q*qty >= 0 || x.leg.q.natAbs < qty.natAbs)) then
    throw "case outside pricing preconditions"
  let bytes := (rows.flatMap image).toArray
  let s := { SvmState.empty with
    stackSp := 1024
    mem := fun j => bytes[(j-4096).toNat]?.getD 165 }
  let (slot,a) := addresses x
  let mut prefixText := ""
  if preview then
    let draft := PlacementDraft.check 1024 slot a (UInt64.ofNat qty.natAbs) (word limit)
      (qty > 0) s
    match draft with
    | .err 6012 _ => prefixText := "invalid "
    | .ok () t =>
      let leg := CollectLeg.leg t 1028
      prefixText := s!"{leg.q} {leg.basis} {leg.trading} {leg.funding} {leg.checkpoint} "
    | _ => throw "unexpected preview error"
  let evaluate := if preview then PlacementPreviewFold.price else PlacementFold.price
  let result := evaluate ((pre++post).map addresses) 1024 slot a (word cash)
    (word frac) (word held) (word fee) (UInt64.ofNat qty.natAbs) (word limit)
    (qty > 0) (restrict == 1) (reduce == 1) s
  let model := PlacementPreview.reserve cash frac held pre post x qty (limit*quantum)
    fee 1 (restrict == 1) (reduce == 1)
  match result, model with
  | .ok n _, some expected =>
    if (n.toNat : Int) != expected then throw "amount disagreement"
    return s!"{prefixText}{expected-held-fee} {expected}"
  | .err 6012 _, none => return prefixText ++ "refuse"
  | _, _ => throw "decision disagreement"

def main (args : List String) : IO Unit := do
  if args != [] && args != ["preview"] then throw (IO.userError "unknown mode")
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let some xs := line.trimAscii.toString.splitOn " " |>.mapM String.toInt?
      | throw (IO.userError "invalid integer")
    match price xs (args == ["preview"]) with
    | .ok result => IO.println result
    | .error e => throw (IO.userError s!"{e} on {line}")
