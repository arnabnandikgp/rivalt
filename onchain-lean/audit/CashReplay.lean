import Venue.Custody

open Venue.Custody

/-- Match tag zero of the FV07B host adapter. Malformed fixtures are test
errors, distinct from the planner declining a well-formed request. -/
def replay (line : String) : IO Unit := do
  let some row := (line.trimAscii.toString.splitOn " ").mapM String.toNat?
    | throw (IO.userError "expected unsigned decimal fields")
  unless row.all (· < 2 ^ 64) do throw (IO.userError "field outside UInt64")
  let [0, c, a, f, p, v, n, w] := row.map UInt64.ofNat
    | throw (IO.userError "expected a tag-zero custody row")
  if w > 1 then throw (IO.userError "invalid direction")
  let s : State := ⟨c, a, f, p, v⟩
  match plan s n (w == 1) with
  | none => IO.println "reject"
  | some t => IO.println s!"{t.cash} {t.active} {t.vault}"

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    replay line
