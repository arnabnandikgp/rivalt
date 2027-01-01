import AdlPermitAccounts
import DefaultPendingWitness
import TradeSnapshot

/-! Revalue the original generation before the guardian marks recovery.
This action does not post a claim, use insurance, or execute an ADL pair. -/
namespace Program.DefaultRecovery
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open MarketReserves (record)
open AdlPermitAccounts (privateRows parents)

@[noinline] def distinctRisk (risk e ma ip l r : Ptr) : SolanaM Unit := do
  requireNonDup risk 2040
  SolanaM.require ((← rawLoadU8 e) != 5 && (← rawLoadU8 ma) != 5 &&
    (← rawLoadU8 ip) != 5 && (← rawLoadU8 l) != 5 && (← rawLoadU8 r) != 5) 2040

@[noinline] def publicRows (g d m st role risk pid : Ptr) : SolanaM Unit := do
  requireSigner g
  record d pid 82 0x1b7329923fe7bfa7
  record m pid 83 0x9ac6e30037d5bedb
  record st pid 51 0xc2a4605fd77b7d00
  record role pid 88 0x9afdf9e918c5db2e
  record risk pid 243 0x0daa795200b17e82
  check ((← loadU8 (dataPtr risk) 242) <= 1)
  requireWritable risk 2000

def extra (cursor n : Ptr) : SolanaM Unit := do
  if h : n = 0 then return ()
  else
    let k ← rawLoadU8 cursor
    SolanaM.require (k != 5) 2040
    SolanaM.require (k < 11 || k == ABI.nonDupMarker) 6008
    extra (← nextCursor cursor) (n-1)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def scope (role e ip now : Ptr) : SolanaM Unit := do
  SolanaM.require (Fund.signedLess now (← loadU64 role 79)) 6001
  SolanaM.require ((← loadU64 ip 129) == (← loadU64 e 94) &&
    !(← Wide.zero (e+182)) && !(← Wide.sign (e+182))) 6034

@[noinline] def live (st role risk e ip : Ptr) : SolanaM Unit := do
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let now ← loadU64 clock 32
  scope role e ip now
  TradeSnapshot.verify st risk (← loadU64 clock 0) now

@[inline] def eligibility (pid first n st role risk e ip l r delta : Ptr) : SolanaM Unit := do
  live st role risk e ip
  AdlPermitWitness.checkLeg ip
  DefaultPendingWitness.membership pid first n ip l r
  AdlPermitWitness.deficit delta ip risk
  SolanaM.require ((← loadU64 risk 214) != 0xffffffffffffffff &&
    (← loadU64 risk 230) != 0xffffffffffffffff) 6010

@[noinline] def update (risk : Ptr) : SolanaM Unit := do
  let rev ← loadU64 risk 214
  let seq ← loadU64 risk 230
  storeU8 risk 213 2
  storeU64 risk 214 (rev+1)
  storeU64 risk 230 (seq+1)

@[noinline] def event (g risk e delta : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 200
  let a := buf+16
  storeU64 buf 0 a
  storeU64 buf 8 181
  storeU64 a 0 0xe3067d552a257027
  storeU8 a 8 7
  memcpy (a+9) (dataPtr e+10) 44
  memcpy (a+53) (keyPtr e) 32
  memcpy (a+85) (dataPtr e+62) 32
  memcpy (a+117) (keyPtr g) 32
  memcpy (a+149) delta 16
  memcpy (a+165) (risk+230) 8
  memcpy (a+173) (risk+214) 8
  sysLogData buf 1

@[noinline] def parse (input pid n : Ptr) : SolanaM Unit := do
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
  let first ← nextCursor r
  distinctRisk risk e ma ip l r
  publicRows g d m st role risk pid
  privateRows e ma ip l r pid
  parents g d m st role risk e ma ip l r pid
  SolanaM.require (n <= 64) 6011
  extra first n
  let delta ← stackAlloc 32
  eligibility pid first n (dataPtr st) (dataPtr role) (dataPtr risk) (dataPtr e)
    (dataPtr ip) (dataPtr l) (dataPtr r) delta
  update (dataPtr risk)
  event g (dataPtr risk) e delta

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  SolanaM.require (tag == 0x50f5ed6c58fc7201) Err.invalidInstructionData
  SolanaM.require (count >= 11) Err.notEnoughAccountKeys
  parse input (after+8+len) (count-11)

end Program.DefaultRecovery
