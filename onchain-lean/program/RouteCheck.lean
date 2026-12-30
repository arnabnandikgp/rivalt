import PlaceWire

/-! Shared schema-7 route checks. ix starts at genesis for either policy.
The caller authenticates accounts, signer and clock, selects the live position,
and validates the profile before invoking these read-only checks. -/
namespace Program.RouteCheck
open LeanSVM

@[noinline] def domain (ix signing market : Ptr) : SolanaM Unit := do
  let chain ← pubkeyEq ix (signing+42)
  let schema ← loadU8 ix 32
  let version ← loadU16 ix 33
  let configured ← loadU16 signing 74
  let wanted ← loadU32 ix 35
  let listed ← loadU32 market 42
  SolanaM.require (chain && schema == 7 && version == 7 && configured == 7 && wanted == listed) 6025

@[noinline] def rights (signer ma now : Ptr) : SolanaM Unit := do
  let owner ← pubkeyEq signer (ma+42)
  let delegate ← pubkeyEq signer (ma+109)
  let expiry ← loadU64 ma 141
  let flags ← loadU8 ma 149
  let kind ← loadU8 ma 79
  let mask : UInt8 := if kind == 1 then 8 else 1
  SolanaM.require (owner || (delegate && (flags &&& mask) != 0 && Fund.signedLess now expiry)) 6025

@[noinline] def current (ix ma record gen : Ptr) : SolanaM Unit := do
  let parent ← loadU64 ix 64
  let before ← loadU64 ma 101
  let sequence ← loadU64 ix 72
  let live ← loadU64 record 108
  let generation ← loadU64 ix 80
  let nonce ← loadU64 ix 88
  let next ← loadU64 record 116
  SolanaM.require (parent == before && sequence == live && generation == gen &&
    gen != 0 && nonce == next) 6025

@[noinline] def window (ix risk slot now : Ptr) : SolanaM Unit := do
  let expires ← loadU64 ix 96
  let stop ← loadU64 ix 104
  let seen ← loadU64 risk 119
  let published ← loadU64 risk 127
  let due ← loadU64 risk 205
  SolanaM.require (slot < expires && Fund.signedLess now stop && Fund.signedLess now due &&
    now < 0x8000000000000000 && Fund.fresh seen published slot now 4000 600) 6025

@[noinline] def verify (ix signing market signer ma record risk gen slot now : Ptr) :
    SolanaM Unit := do
  domain ix signing market
  rights signer ma now
  current ix ma record gen
  window ix risk slot now

end Program.RouteCheck
