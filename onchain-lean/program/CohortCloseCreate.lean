import MarketReserves

namespace Program.CohortCloseCreate
open LeanSVM Owner
open AccountView (keyPtr)

/-- Six instruction-bound seeds use bytes 0 through 95. Append the
bump descriptor at 96 and reuse the checked address at 112 for the
outer group. The bump at 144 and the literal at 145 stay live. -/
@[inline] def derive (dst pid buf : Ptr) : SolanaM UInt8 := do
  check ((← tryFindProgramAddress buf 6 pid (buf+112) (buf+144)) == 0)
  requireKeyEq (buf+112) (keyPtr dst) Err.invalidSeeds
  seed buf 96 (buf+144) 1
  seed buf 112 buf 7
  loadU8 buf 144

@[inline] def first (payer receipt sys pid buf : Ptr) : SolanaM UInt8 := do
  let current ← AccountView.lamports receipt
  let bump ← derive receipt pid buf
  MarketReserves.pay payer receipt sys pid 370 (buf+16) current
  return bump

@[noinline] def frozen (payer d receipt sys pid ix : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x74706965636572
  seed buf 0 (buf+145) 7
  seed buf 16 (keyPtr d) 32
  seed buf 32 (ix+8) 32
  seed buf 48 (ix+51) 1
  seed buf 64 (ix+52) 8
  seed buf 80 (ix+60) 8
  first payer receipt sys pid buf

@[noinline] def settlement (payer receipt progress sys pid : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x5f74706965636572
  storeU32 buf 153 0x74746573
  storeU16 buf 157 0x656c
  seed buf 0 (buf+145) 14
  seed buf 16 (keyPtr receipt) 32
  MarketReserves.allocate payer progress sys pid pid 103 buf 2

@[inline] def headers (receipt progress : Ptr) (r g : UInt8) : SolanaM Unit := do
  Create.init receipt 0xce0df12a564da44a r
  Create.init progress 0x261d9ad26fda9fd7 g

/-- The caller authenticates the payer and System program and supplies
the instruction starting at the discriminator. Writes remain provisional. -/
@[noinline] def pair (payer d receipt progress sys pid ix : Ptr) : SolanaM Unit := do
  let r ← frozen payer d receipt sys pid ix
  let g ← settlement payer receipt progress sys pid
  headers receipt progress r g

end Program.CohortCloseCreate
