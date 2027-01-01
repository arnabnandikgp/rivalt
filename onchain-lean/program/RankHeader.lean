import RankMenu

namespace Program.RankHeader
open LeanSVM

@[inline] def offset (g : Ptr) := 16+g*8

/-- The generation count precedes the vector count. Each length must
fit in the remaining instruction bytes before the next variable read. -/
@[noinline] def decode (p len : Ptr) : SolanaM Ptr := do
  SolanaM.require (16 <= len) Err.invalidInstructionData
  let g := (← loadU32 p 8).toUInt64
  SolanaM.require (offset g <= len) Err.invalidInstructionData
  let n := (← loadU32 (p+g*8) 12).toUInt64
  SolanaM.require (offset g+n*24 <= len) Err.invalidInstructionData
  return n

@[noinline] def validate (p makers q n : Ptr) : SolanaM Unit := do
  let g := (← loadU32 p 8).toUInt64
  SolanaM.require (1 <= makers && makers <= 3 && makers == g && 0 < q && 1 <= n && n <= 16) 6025
  RankMenu.vectors (p+offset makers) makers q n

end Program.RankHeader
