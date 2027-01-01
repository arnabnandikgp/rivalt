import DefaultPendingAccounts
import DefaultPendingWitness
import TradeSnapshot

/-! Record one live isolated deficit. An existing cross hold keeps its
epoch and revision, after the same checked policy preview as a new case. -/
namespace Program.DefaultPending
open LeanSVM Owner DefaultPendingAccounts
open AccountView (keyPtr dataPtr nextCursor)

def extra (cursor n : Ptr) : SolanaM Unit := do
  if h : n = 0 then return ()
  else
    let k ← rawLoadU8 cursor
    SolanaM.require (k != 0 && k != 4 && k != 9) 2040
    SolanaM.require (k < 11 || k == ABI.nonDupMarker) 6008
    extra (← nextCursor cursor) (n-1)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def live (st risk clock : Ptr) : SolanaM Unit := do
  check ((← getClock clock) == 0)
  SolanaM.require ((← loadU8 risk 242) == 0) 6020
  TradeSnapshot.verify st risk (← loadU64 clock 0) (← loadU64 clock 32)

@[inline] def eligibility (pid first n st risk ip l r delta clock : Ptr) : SolanaM Unit := do
  live st risk clock
  AdlPermitWitness.checkLeg ip
  DefaultPendingWitness.membership pid first n ip l r
  AdlPermitWitness.deficit delta ip risk

@[inline] def next (status : UInt8) (prior : Ptr) : Ptr :=
  if status == 0 then prior + 1 else prior

@[noinline] def policy (risk ix : Ptr) : SolanaM Unit := do
  let epoch ← loadU64 risk 222
  let revision ← loadU64 risk 214
  SolanaM.require (epoch != 0xffffffffffffffff && revision != 0xffffffffffffffff) 6010
  let status ← loadU8 risk 213
  SolanaM.require (status <= 1 && next status epoch == (← loadU64 ix 8)) 6034
  SolanaM.require ((← loadU64 risk 230) != 0xffffffffffffffff) 6010

@[noinline] def mark (risk delta : Ptr) : SolanaM Unit := do
  Wide.product (delta+16) (← loadU64 risk 135) 1000000

@[noinline] def firstCase (d m risk ip dst ix : Ptr) (bump : UInt8) : SolanaM Unit := do
  Create.init dst 0x1a9593cbca88e89e bump
  let a := dataPtr dst
  memcpy (a+10) (keyPtr d) 32
  memcpy (a+42) (dataPtr m+42) 4
  memcpy (a+46) (ix+8) 8
  storeU64 a 54 (next (← loadU8 risk 213) (← loadU64 risk 214))
  memcpy (a+62) (keyPtr ip) 32

@[noinline] def lastCase (risk ip r dst delta clock : Ptr) : SolanaM Unit := do
  let a := dataPtr dst
  let i := dataPtr ip
  memcpy (a+94) (i+129) 8
  memcpy (a+102) (r+108) 8
  memcpy (a+110) (risk+111) 8
  memcpy (a+118) (risk+197) 8
  memcpy (a+126) clock 8
  memcpy (a+134) (delta+16) 16
  memcpy (a+150) (risk+181) 16
  memcpy (a+166) (i+57) 8
  memcpy (a+174) (i+45) 8
  memcpy (a+182) delta 16

@[inline] def write (d m risk ip r dst ix delta clock : Ptr) (bump : UInt8) : SolanaM Unit := do
  firstCase d m risk ip dst ix bump
  lastCase risk ip r dst delta clock

@[noinline] def update (risk ix : Ptr) : SolanaM Unit := do
  let status ← loadU8 risk 213
  let revision ← loadU64 risk 214
  let sequence ← loadU64 risk 230
  storeU8 risk 213 1
  storeU64 risk 214 (next status revision)
  storeU64 risk 222 (← loadU64 ix 8)
  storeU64 risk 230 (sequence + 1)
  storeU8 risk 242 1

@[noinline] def event (risk dst : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 168
  let a := buf+16
  let e := dataPtr dst
  storeU64 buf 0 a
  storeU64 buf 8 149
  storeU64 a 0 0x2bf900fc66c607c2
  storeU8 a 8 7
  memcpy (a+9) (e+10) 36
  memcpy (a+45) (keyPtr dst) 32
  memcpy (a+77) (e+62) 32
  memcpy (a+109) (e+46) 16
  memcpy (a+125) (risk+230) 8
  memcpy (a+133) (e+182) 16
  sysLogData buf 1

@[noinline] def parse (input pid ix n : Ptr) : SolanaM Unit := do
  let g := Input.firstAccount input
  let d ← nextCursor g
  let m ← nextCursor d
  let st ← nextCursor m
  let risk ← nextCursor st
  let ma ← nextCursor risk
  let ip ← nextCursor ma
  let l ← nextCursor ip
  let r ← nextCursor l
  let dst ← nextCursor r
  let sys ← nextCursor dst
  let first ← nextCursor sys
  publicRows g d m st risk pid
  privateRows ma ip l r pid
  destination dst sys
  let bump ← allocate g d m dst sys pid ix
  parents d m st risk ma ip l r pid
  SolanaM.require (n <= 64) 6011
  extra first n
  let delta ← stackAlloc 32
  let clock ← stackAlloc 40
  let h := dataPtr risk
  eligibility pid first n (dataPtr st) h (dataPtr ip) (dataPtr l) (dataPtr r) delta clock
  policy h ix
  mark h delta
  write d m h ip (dataPtr r) dst ix delta clock bump
  update h ix
  event h dst

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  SolanaM.require (tag == 0x4810169563e649cb) Err.invalidInstructionData
  SolanaM.require (count >= 11) Err.notEnoughAccountKeys
  SolanaM.require (len >= 16) Err.invalidInstructionData
  parse input (after+8+len) (after+8) (count-11)

end Program.DefaultPending
