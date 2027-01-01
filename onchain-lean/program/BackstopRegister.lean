import BudgetChange
import BackstopExit
import LaneStart
import MarketReserves

namespace Program.BackstopRegister
open LeanSVM Owner

/-- The owner is a distinct writable signer. Compact duplicates of
writable accounts are rejected before any System instruction. -/
@[inline] def parent (x pid n tag : Ptr) : SolanaM Unit := do
  let k ← rawLoadU8 x
  requireNonDup x (if k == 1 then 2040 else if k == 0 then Err.illegalOwner else Err.invalidAccountData)
  BackstopExit.record x pid n tag

@[noinline] def signers (g o c d m pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireNonDup o 2040
  requireSigner o
  requireWritable o Err.missingRequiredSignature
  parent c pid 42 0x288348732b65272d
  parent d pid 82 0x1b7329923fe7bfa7
  parent m pid 83 0x9ac6e30037d5bedb

@[noinline] def records (b src pid : Ptr) : SolanaM Unit := do
  requireNonDup b 2040
  BackstopExit.record b pid 76 0x462906f4ce9d4e28
  requireWritable b 2000
  requireNonDup src 2040
  BackstopExit.record src pid 162 0x30a1c450c38e1198
  let n ← loadU32 (AccountView.dataPtr src) 150
  check ((← AccountView.dataLen src) >= 162 + 96 * n.toUInt64)
  requireWritable src 2000

@[noinline] def targets (root pos cap sys : Ptr) : SolanaM Unit := do
  requireNonDup root 2040
  requireNonDup pos 2040
  requireNonDup cap 2040
  let k ← rawLoadU8 sys
  requireNonDup sys (if k == 1 || (k >= 5 && k <= 9) then 2040 else 2007)
  SolanaM.require (!(← Create.nonzero (AccountView.keyPtr sys))) 2007
  check (← AccountView.isExecutable sys)

@[inline] def headers (g o c d m b src root pos cap sys pid : Ptr) : SolanaM Unit := do
  signers g o c d m pid
  records b src pid
  targets root pos cap sys

@[noinline] def margin (o root sys pid ix : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6e696772616d
  seed buf 0 (buf+145) 6
  seed buf 16 (AccountView.keyPtr o) 32
  seed buf 32 (ix+8) 4
  MarketReserves.allocate o root sys pid pid 1698 buf 3

@[noinline] def position (o pos sys pid root m : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6f7369
  seed buf 0 (buf+145) 3
  seed buf 16 (AccountView.keyPtr root) 32
  seed buf 32 (AccountView.dataPtr m+42) 4
  seed buf 48 (buf+148) 2
  MarketReserves.allocate o pos sys pid pid 157 buf 4

@[noinline] def capacity (o cap sys pid root m : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x706f74736b636162
  storeU32 buf 153 0x7061635f
  seed buf 0 (buf+145) 12
  seed buf 16 (AccountView.keyPtr root) 32
  seed buf 32 (AccountView.dataPtr m+42) 4
  MarketReserves.allocate o cap sys pid pid 127 buf 3

/-- A represented market and generation may remain in a cleared slot.
The vector width was checked from the account image, independently of
the usual 16-slot allocation of a new margin. -/
@[noinline] def leg (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 p 4) == 0 && (← loadU64 p 12) == 0 &&
    (← loadU64 p 20) == 0 && (← loadU64 p 28) == 0 && (← loadU64 p 36) == 0 &&
    (← loadU64 p 44) == 0 && (← loadU64 p 52) == 0 && (← loadU64 p 60) == 0 &&
    (← loadU64 p 68) == 0 && (← loadU64 p 84) == 0 && (← loadU32 p 92) == 0) 6006

def legs (p remaining : Ptr) : SolanaM Unit := do
  if h : remaining = 0 then
    return ()
  else
    leg (p+96*(remaining-1))
    legs p (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

@[noinline] def source (o d src pid : Ptr) : SolanaM Unit := do
  BackstopExit.address src o pid 0x6e696772616d 0 6
  let s := AccountView.dataPtr src
  requireKeyEq (s+42) (AccountView.keyPtr o) 2001
  requireKeyEq (s+10) (AccountView.keyPtr d) 2001
  let n := (← loadU32 s 150).toUInt64
  SolanaM.require ((← loadU8 s 8) == 7 && (← loadU32 s 78) == 0 &&
    (← loadU8 s 82) == 0 && (← loadU64 s 91) == 0 &&
    (← loadU64 s (154+96*n)) == 0) 6006
  legs (s+154) n

@[noinline] def authorities (g c d m b pid : Ptr) : SolanaM Unit := do
  FirmEnroll.protocol g c pid
  ProducerEnroll.domain d pid
  BudgetOpen.address m pid
  requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr d) 2001
  SolanaM.require ((← loadU8 (AccountView.dataPtr m) 8) == 7) 6007
  BudgetChange.identity m b pid
  requireKeyEq (AccountView.dataPtr b+10) (AccountView.keyPtr m) 2001
  SolanaM.require ((← loadU8 (AccountView.dataPtr b) 8) == 7) 6004

@[inline] def parents (g o c d m b src pid : Ptr) : SolanaM Unit := do
  authorities g c d m b pid
  source o d src pid

def extra (cursor remaining : Ptr) : SolanaM Unit := do
  if h : remaining = 0 then
    SolanaM.fail 6000
  else
    let next ← AccountView.nextCursor cursor
    let k ← rawLoadU8 next
    SolanaM.require (!(k == 1 || (k >= 5 && k <= 9))) 2040
    extra next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

@[inline] def terms (amount lots stress cooldown : Ptr) : SolanaM Unit := do
  SolanaM.require (amount > 0 && stress <= amount && cooldown > 0 &&
    cooldown <= 0x7fffffffffffffff) 6009
  SolanaM.require (lots > 0 && lots <= 100000000) 6011

/-- A backstop assignment consumes the same exposure budget as an ordinary
maker. The source gives cash to the isolated position, never to its new root. -/
@[noinline] def reserve (b src pos amount lots stress cooldown : Ptr) : SolanaM Unit := do
  terms amount lots stress cooldown
  LaneStart.assign (AccountView.dataPtr b) lots
  move (AccountView.dataPtr src+83) (AccountView.dataPtr pos+45) amount
  bump (AccountView.dataPtr src) 101

@[noinline] def rootData (root d o ix : Ptr) (rb : UInt8) : SolanaM Unit := do
  ProducerEnroll.writeMargin root d o ix rb
  let out := AccountView.dataPtr root
  storeU8 out 79 2
  storeU16 out 99 1

@[noinline] def capData (root pos cap ix : Ptr) (cb : UInt8) : SolanaM Unit := do
  Create.init cap 0x12de1c2710f6f5cd cb
  let out := AccountView.dataPtr cap
  memcpy (out+10) (AccountView.keyPtr root) 32
  memcpy (out+42) (AccountView.keyPtr pos) 32
  memcpy (out+74) (AccountView.dataPtr pos+53) 4
  memcpy (out+78) (ix+20) 8
  memcpy (out+94) (ix+28) 16
  storeU8 out 118 1
  storeU64 out 119 1

@[inline] def finish (o d m b src root pos cap ix : Ptr) (rb pb cb : UInt8) : SolanaM Unit := do
  let amount ← loadU64 ix 12
  reserve b src pos amount (← loadU64 ix 20) (← loadU64 ix 28) (← loadU64 ix 36)
  rootData root d o ix rb
  LaneStart.positionData root m pos pb
  capData root pos cap ix cb
  emit src src pos amount 2
  BackstopExit.emit (AccountView.dataPtr root) (AccountView.dataPtr cap) (AccountView.keyPtr cap)

@[noinline] def parse (input ix len pid n : Ptr) : SolanaM Unit := do
  let g := Input.firstAccount input
  let o ← AccountView.nextCursor g
  let c ← AccountView.nextCursor o
  let d ← AccountView.nextCursor c
  let m ← AccountView.nextCursor d
  let b ← AccountView.nextCursor m
  let src ← AccountView.nextCursor b
  let root ← AccountView.nextCursor src
  let pos ← AccountView.nextCursor root
  let cap ← AccountView.nextCursor pos
  let sys ← AccountView.nextCursor cap
  headers g o c d m b src root pos cap sys pid
  let rb ← margin o root sys pid ix
  let pb ← position o pos sys pid root m
  let cb ← capacity o cap sys pid root m
  parents g o c d m b src pid
  SolanaM.require (len >= 44) Err.invalidInstructionData
  if n == 11 then
    finish o d m b src root pos cap ix rb pb cb
  else
    SolanaM.require (n <= 255) 6000
    extra sys (n-11).toUInt8.toUInt64

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 12) Err.invalidInstructionData
  SolanaM.require ((← rawLoadU64 (after+8)) == 0xf913de0f24a1475c) Err.invalidInstructionData
  SolanaM.require (n >= 11) Err.notEnoughAccountKeys
  parse input (after+8) len (after+8+len) n

end Program.BackstopRegister
