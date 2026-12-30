import RouteCheck

/-! Common order row encoding. A packed caller first clears the selected
390-byte row. An individual replacement preserves its unused trailing bytes. -/
namespace Program.PlaceStore
open LeanSVM

@[noinline] def header (p margin financial signer id : Ptr) (bump : UInt8) : SolanaM Unit := do
  storeU64 p 0 0x68becf5a2b41977d
  storeU8 p 8 7
  storeU8 p 9 bump
  memcpy (p+10) margin 32
  storeU64 p 42 id
  memcpy (p+50) financial 32
  memcpy (p+82) signer 32

@[noinline] def intent (p ix count : Ptr) : SolanaM Unit := do
  memcpy p (ix+28) 32
  memcpy (p+32) (ix+61) 7
  memcpy (p+39) (ix+8) 20
  memcpy (p+59) (ix+76) 8
  memcpy (p+67) (ix+124) (20+count*44)

@[noinline] def balance (p gen revision qty risk fee : Ptr) : SolanaM Unit := do
  storeU64 p 0 gen
  storeU64 p 8 revision
  storeU64 p 16 qty
  storeU64 p 24 risk
  storeU64 p 32 qty
  storeU64 p 40 risk
  storeU64 p 48 fee
  storeU8 p 56 1

@[noinline] def place (p ix margin financial signer id gen revision risk : Ptr)
    (bump : UInt8) : SolanaM Unit := do
  let count := (← loadU32 ix 140).toUInt64
  let qty ← loadU64 ix 68
  let fee ← loadU64 ix 84
  header p margin financial signer id bump
  intent (p+114) ix count
  balance (p+201+count*44) gen revision qty risk fee

end Program.PlaceStore
