import Rivalt.Payment

open Rivalt.Payment

-- Preserve both signed categories even though the gate uses net credit.
def decode : Nat → Nat → List Int → List Row
  | shards, i, cash :: trading :: funding :: tail =>
    ⟨i % shards, ⟨(trading + funding).toNat, cash.toNat⟩⟩ :: decode shards (i+1) tail
  | _, _, [] => []
  | _, _, _ => panic! "incomplete slot"

def balances : List Int → List (Int × Int)
  | _ :: t :: f :: tail => (t, f) :: balances tail
  | _ => []

def main : IO Unit := do
  let input ← IO.getStdin
  let mut slots : List Row := []
  let mut claims : List (Int × Int) := []
  let mut pool := 0
  let mut cash := 0
  let mut fees := 0
  let mut earmark := 0
  let mut vault := 0
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let cmd := (line.trim.splitOn " ").map String.toInt!
    match cmd with
    | 0 :: count :: f :: e :: v :: data =>
      slots := decode count.toNat 0 data
      claims := balances data
      pool := Rivalt.Payout.due (slots.map Row.slot)
      cash := Rivalt.Payout.active (slots.map Row.slot)
      fees := f.toNat
      earmark := e.toNat
      vault := v.toNat
    | [1, target, req, minimum] =>
      let i := target.toNat
      let some row := slots[i]? | throw (IO.userError "missing target")
      let s : Input := {
        left := slots.take i, target := row, right := slots.drop (i+1)
        pool, cash, posted := fees, settlement := pool + earmark, earmarked := earmark, vault
        gate := ⟨true, 0, 0, 0, 0⟩, blockers := 0
        request := req.toNat, minimum := minimum.toNat }
      let t := attempt s
      slots := t.rows
      pool := t.pool
      cash := t.cash
      let k := row.shard
      let counts := [s.pool - pool, t.target.slot.cash, t.target.slot.owed, pool, cash,
        t.settlement, (slots.map (credit k)).sum, (slots.map (member k)).sum]
      let some (trading, funding) := claims[i]? | throw (IO.userError "missing categories")
      let paid := s.pool - pool
      let (x, y) := if paid = 0 then (trading, funding) else categories trading funding paid
      claims := claims.set i (x, y)
      let scale : Int := 1000000000000
      IO.println s!"{String.intercalate " " (counts.map toString)} {x * scale} {y * scale}"
    | _ => throw (IO.userError "invalid command")
