import AdlPermitAccounts
import AdlPermitWitness
import TradeSnapshot

/-! This entry records an unused, expiring permit. A digest attests that
a report was supplied. Its contents and all checks for pair execution
are outside this instruction. -/
namespace Program.AdlPermit
open LeanSVM Owner AdlPermitAccounts
open AccountView (keyPtr dataPtr nextCursor)

@[noinline] def decode (ix len : Ptr) : SolanaM Bool := do
  SolanaM.require (len >= 89) Err.invalidInstructionData
  let tag ← loadU8 ix 88
  SolanaM.require (tag == 0 || (tag == 1 && len >= 121)) Err.invalidInstructionData
  return tag == 1

def extra (cursor n : Ptr) : SolanaM Unit := do
  if h : n = 0 then return ()
  else
    let k ← rawLoadU8 cursor
    SolanaM.require (k != 0 && k != 11) 2040
    SolanaM.require (k < 13 || k == ABI.nonDupMarker) 6008
    extra (← nextCursor cursor) (n-1)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def scope (ix role e ip now : Ptr) : SolanaM Unit := do
  let expires ← loadU64 ix 48
  SolanaM.require ((← Create.nonzero (ix+16)) && (← Create.nonzero (ix+56)) &&
    Fund.signedLess now expires && !Fund.signedLess (← loadU64 role 79) expires) 6001
  SolanaM.require ((← loadU64 e 166) != 0 && !(← Wide.zero (e+182)) &&
    !(← Wide.sign (e+182)) && (← loadU64 ip 129) == (← loadU64 e 94) &&
    (← loadU64 ip 57) != 0) 6034

@[noinline] def live (ix st role risk e ip : Ptr) : SolanaM Unit := do
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let now ← loadU64 clock 32
  scope ix role e ip now
  TradeSnapshot.verify st risk (← loadU64 clock 0) now

@[inline] def eligibility (pid first n ix st role risk e ip l r delta : Ptr) : SolanaM Unit := do
  live ix st role risk e ip
  AdlPermitWitness.checkLeg ip
  AdlPermitWitness.membership pid first n ip l r
  AdlPermitWitness.deficit delta ip risk

@[inline] def endFields (tail ix e : Ptr) : SolanaM Unit := do
  memcpy tail (ix+16) 32
  memcpy (tail+32) (ix+8) 8
  memcpy (tail+40) (ix+48) 8
  memcpy (tail+48) (e+94) 8
  memcpy (tail+56) (e+54) 8
  storeU8 tail 64 0

@[noinline] def write (role e dst ix : Ptr) (bump : UInt8) (named : Bool) : SolanaM Unit := do
  Create.init dst 0x234f8202b80cb908 bump
  let a := dataPtr dst
  memcpy (a+10) (dataPtr e+10) 32
  memcpy (a+42) (dataPtr e+42) 4
  memcpy (a+46) (keyPtr e) 32
  memcpy (a+78) (keyPtr role) 32
  if named then
    memcpy (a+110) (ix+88) 33
    endFields (a+143) ix (dataPtr e)
  else
    storeU8 a 110 0
    endFields (a+111) ix (dataPtr e)

@[noinline] def event (g e dst ix delta : Ptr) (named : Bool) : SolanaM Unit := do
  let buf ← stackAlloc 288
  let a := buf+16
  storeU64 buf 0 a
  storeU64 buf 8 (if named then 270 else 238)
  storeU64 a 0 0x1a167af73e64a262
  storeU8 a 8 7
  memcpy (a+9) (dataPtr e+10) 44
  memcpy (a+53) (keyPtr e) 32
  memcpy (a+85) (keyPtr dst) 32
  memcpy (a+117) (keyPtr g) 32
  if named then
    memcpy (a+149) (ix+16) 105
    memcpy (a+254) delta 16
    sysLogData buf 1
  else
    memcpy (a+149) (ix+16) 73
    memcpy (a+222) delta 16
    sysLogData buf 1

@[noinline] def parse (input pid ix len n : Ptr) : SolanaM Unit := do
  let g := Input.firstAccount input
  let d ← nextCursor g
  let m ← nextCursor d
  let st ← nextCursor m
  let role ← nextCursor st
  let risk ← nextCursor role
  let e ← nextCursor risk
  let ma ← nextCursor e
  let ip ← nextCursor ma
  let l ← nextCursor ip
  let r ← nextCursor l
  let dst ← nextCursor r
  let sys ← nextCursor dst
  let first ← nextCursor sys
  publicRows g d m st role risk pid
  privateRows e ma ip l r pid
  destination dst sys
  let bump ← allocate g role e dst sys pid ix
  parents g d m st role risk e ma ip l r pid
  let named ← decode ix len
  SolanaM.require (n <= 64) 6011
  extra first n
  let delta ← stackAlloc 32
  eligibility pid first n ix (dataPtr st) (dataPtr role) (dataPtr risk) (dataPtr e)
    (dataPtr ip) (dataPtr l) (dataPtr r) delta
  write role e dst ix bump named
  event g e dst ix delta named

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  SolanaM.require (tag == 0x1f0d8966609fbd93) Err.invalidInstructionData
  SolanaM.require (count >= 13) Err.notEnoughAccountKeys
  SolanaM.require (len >= 16) Err.invalidInstructionData
  parse input (after+8+len) (after+8) len (count-13)

end Program.AdlPermit
