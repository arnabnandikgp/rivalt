import Rivalt

def execute (group : String) (row : List Int) : Option (List Int) :=
  match group with
  | "custody" => Rivalt.Cash.replay row
  | "risk" => Rivalt.Inventory.replay row
  | "loss" => Rivalt.Resolution.replay row
  | "routing" => Rivalt.Execution.replay row
  | _ => none

def main (args : List String) : IO Unit := do
  let [group] := args | throw (IO.userError "expected group")
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let row := (line.trim.splitOn " ").map String.toInt!
    match execute group row with
    | none => IO.println "reject"
    | some xs => IO.println (String.intercalate " " (xs.map toString))
