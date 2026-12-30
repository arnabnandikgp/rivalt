import Venue.Portfolio

open Venue.Portfolio

def rows : List Int → Option (List Row)
  | [] => some []
  | m :: q :: b :: t :: f :: j :: p :: i :: initial :: maintenance :: rest => do
    guard (0 ≤ m ∧ m < 2^32)
    return ⟨UInt32.ofNat m.toNat, ⟨q,b,t,f,j⟩, p,i,initial,maintenance⟩ :: (← rows rest)
  | _ => none

def fields (c : Collection) : List Int :=
  let l := c.position
  [c.market.toNat, l.q, l.basis, l.trading, l.funding, l.checkpoint, c.atoms, c.pool, c.dust]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let some (cash :: held :: n :: rest) := (line.trimAscii.toString.splitOn " ").mapM String.toInt?
      | throw (IO.userError "bad portfolio header")
    let some xs := rows rest | throw (IO.userError "bad portfolio row")
    match plan cash held n xs with
    | none => IO.println "reject"
    | some (available, cs) =>
      IO.println (String.intercalate " " ((available :: cs.flatMap fields).map toString))
