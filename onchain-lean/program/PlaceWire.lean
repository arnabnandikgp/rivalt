import RestingTerms

/-! Shared argument decoder for the two durable order placement instructions.
A successful decode locates the revision. Candidate policy runs after the
account and live order checks, including for a decodable count outside 1–3. -/
namespace Program.PlaceWire
open LeanSVM

@[inline] def tag (packed : Bool) : UInt64 :=
  if packed then 0x41b4e3ae5290a61e else 0x0db3eb378d9d4b18

@[inline] def flags (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 p 8) <= 1 && (← loadU8 p 9) <= 1 &&
    (← loadU8 p 10) <= 1 && (← loadU8 p 67) <= 1) Err.invalidInstructionData

@[noinline] def decode (p len : Ptr) (packed : Bool) : SolanaM Ptr := do
  let floor : Ptr := if packed then 160 else 152
  SolanaM.require (floor <= len) Err.invalidInstructionData
  SolanaM.require ((← loadU64 p 0) == tag packed) Err.invalidInstructionData
  flags p
  let n := (← loadU32 p 140).toUInt64
  SolanaM.require (floor + n*44 <= len) Err.invalidInstructionData
  return p + 144 + n*44

@[noinline] def conditions (p : Ptr) : SolanaM Unit := do
  RestingTerms.trigger (← loadU8 p 19) (← loadU64 p 20)
  RestingTerms.candidates (p+144) (← loadU32 p 140).toUInt64 (← loadU64 p 68)
    ((← loadU8 p 8) == 1)

end Program.PlaceWire
