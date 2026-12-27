import Venue.Engine

def main : IO Unit := do
  for op in Venue.Engine.table do
    IO.println (String.intercalate " " (op.name :: op.tag.map (fun n => toString n.toNat)))
