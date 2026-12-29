import Venue.Wire

/-! The four governance selectors each identify a fixed Borsh tuple. Only
the arguments are sliced. The signed bytes still locate the receiver. -/
namespace Venue.GovernArgs
open Wire

abbrev role : Bytes := [36,223,162,98,168,209,75,151]
abbrev status : Bytes := [101,175,83,107,200,141,155,182]
abbrev config : Bytes := [235,252,189,200,118,201,5,252]
abbrev maintenance : Bytes := [82,251,31,123,11,149,198,159]

def arguments (ix : Bytes) :=
  if ix.take 8 = role then ix.take 16
  else if ix.take 8 = status then ix.take 17
  else if ix.take 8 = config then ix.take 52
  else if ix.take 8 = maintenance then ix.take 18
  else ix

theorem selector (ix : Bytes) : (arguments ix).take 8 = ix.take 8 := by
  unfold arguments
  repeat' split
  all_goals simp [List.take_take]

theorem bounded (ix : Bytes) : (arguments ix).length ≤ ix.length := by
  unfold arguments
  repeat' split
  all_goals simp <;> omega

theorem firstWord (ix : Bytes) : read (arguments ix) 8 8 = read ix 8 8 := by
  unfold arguments Wire.read
  repeat' split
  all_goals simp [List.drop_take,List.take_take]

end Venue.GovernArgs
