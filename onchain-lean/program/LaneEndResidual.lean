import LaneEndAccess

namespace Program.LaneEndResidual
open LeanSVM Owner

/-- Search an unordered account tail by key. Skipping a duplicate must never
read a key from the eight-byte duplicate marker. -/
def seek (cursor key n fault : Ptr) : SolanaM Ptr := do
  if h : n = 0 then
    SolanaM.require false fault
    return 0
  else
    let a ← AccountView.nextCursor cursor
    if (← rawLoadU8 a) == ABI.nonDupMarker then
      if ← pubkeyEq (AccountView.keyPtr a) key then return a
    seek a key (n-1) fault
termination_by n.toNat
decreasing_by
  have hz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have ho : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le, ho]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [ho]; omega)

@[noinline] def validate (cursor n seen : Ptr) : SolanaM Unit := do
  if h : n = 0 then
    return ()
  else
    let a ← AccountView.nextCursor cursor
    let i ← rawLoadU8 a
    let mask ← if i == ABI.nonDupMarker then pure seen else do
      SolanaM.require (i != 1 && i != 3 && i != 4 && i != 5) 2040
      let bit := (1 : UInt64) <<< i.toUInt64
      SolanaM.require (i < 6 && (bit &&& seen) == 0) 6008
      pure (seen ||| bit)
    validate a (n-1) mask
termination_by n.toNat
decreasing_by
  have hz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have ho : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le, ho]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [ho]; omega)

@[inline] def read (a pid size tag : Ptr) : SolanaM Ptr := do
  requireKeyEq (AccountView.ownerPtr a) pid 6004
  SolanaM.require (!(← AccountView.isExecutable a) && (← AccountView.dataLen a) == size) 6004
  let p := AccountView.dataPtr a
  SolanaM.require ((← loadU64 p 0) == tag) 6004
  return p

@[noinline] def residual (pos n m pid : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 128
  storeU64 buf 64 0x725f726564617274
  storeU64 buf 72 0x6c617564697365
  storeU16 buf 80 0
  seed buf 0 (buf+64) 15
  seed buf 16 (m+10) 32
  seed buf 32 (m+42) 32
  seed buf 48 (buf+80) 2
  check ((← tryFindProgramAddress buf 4 pid (buf+88) (buf+120)) == 0)
  let a ← seek pos (buf+88) n 6002
  requireWritable a 6028
  let r ← read a pid 100 0x0e0fb2e4ecaecd73
  requireKeyEq (r+10) (m+10) 6002
  requireKeyEq (r+42) (m+42) 6002
  SolanaM.require ((← loadU8 r 8) == 7 && (← loadU16 r 74) == 0) 6002
  return r

@[noinline] def ledger (pos n m pid : Ptr) : SolanaM Ptr := do
  let dom ← seek pos (m+10) n 6002
  let d ← read dom pid 82 0x1b7329923fe7bfa7
  let buf ← stackAlloc 96
  storeU64 buf 48 0x6e69616d6f64
  seed buf 0 (buf+48) 6
  seed buf 16 (d+10) 2
  check ((← tryFindProgramAddress buf 2 pid (buf+56) (buf+88)) == 0)
  requireKeyEq (buf+56) (m+10) 6002
  SolanaM.require ((← loadU8 d 8) == 7) 6002
  storeU64 buf 48 0x68736163
  seed buf 0 (buf+48) 4
  seed buf 32 (buf+52) 2
  check ((← tryFindProgramAddress buf 3 pid (buf+56) (buf+88)) == 0)
  let a ← seek pos (buf+56) n 6013
  requireWritable a 6028
  let l ← read a pid 76 0x9b8205a5585c3a7f
  requireKeyEq (l+10) (m+10) 6004
  SolanaM.require ((← loadU8 l 8) == 7 && (← loadU16 l 42) == 0) 6004
  return l

end Program.LaneEndResidual
