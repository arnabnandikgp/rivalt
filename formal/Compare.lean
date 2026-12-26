import Rivalt.Pilot

open Rivalt.Pilot

def compareRow (row : List Nat) : String :=
  match row with
  | [0, s, d, n] =>
    match move s d n with
    | none => "reject"
    | some (a, b) => s!"{a} {b}"
  | [1, q, c, p, r, m, flag] =>
    match fund q c p r m (flag != 0) with
    | none => "reject"
    | some n =>
      let scale : Int := 1000000000000
      let delta := -(n : Int) * scale
      s!"{n} {c+n} {p-n} {((q-n : Nat) : Int)*scale} 0 {delta} {delta} 0"
  | _ => "invalid input"

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    IO.println (compareRow ((line.trim.splitOn " ").map String.toNat!))
