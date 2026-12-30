import PlacementFunding

/-! Placement including preview and portfolio boundaries. q is signed. Prices
are supplied in subatoms and account adjustments in index ticks. -/
open Program Venue Portfolio

def quote (xs : List Int) : Except String String := do
  let [cash,frac,reserved,q,entry,realized,mark,qty,limit,fee,generation,im,restricted,
      reduceOnly,otherQ,otherMark,otherLoss] := xs | throw "expected seventeen integers"
  let selected : Row := ⟨1,⟨q,q*entry*quantum,realized,0,0⟩,mark*quantum,0,im,0⟩
  let sibling : Row := ⟨2,⟨otherQ,otherQ*otherMark*quantum,-otherLoss,0,0⟩,otherMark*quantum,0,1375,0⟩
  let result := PlacementPreview.reserve cash frac reserved [] [sibling] selected qty
    (limit*quantum) fee generation (restricted == 1) (reduceOnly == 1)
  match result with
  | some total => return s!"{total - reserved - fee} {total}"
  | none => return "refuse"

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let some xs := line.trimAscii.toString.splitOn " " |>.mapM String.toInt?
      | throw (IO.userError "invalid integer")
    match quote xs with
    | .ok result => IO.println result
    | .error e => throw (IO.userError e)
