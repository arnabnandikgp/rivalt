import Owner

namespace Program.BackstopExit
open LeanSVM Owner

/-- Request only. A notice changes no backing or reservation, even after expiry.
The local backstop-capital profile enables this selector. -/
@[noinline] def record (p pid size tag : Ptr) : SolanaM Unit := do
  requireKeyEq (AccountView.ownerPtr p) pid Err.illegalOwner
  let n ← AccountView.dataLen p
  SolanaM.require (n >= 8) Err.accountDataTooSmall
  check (n >= size)
  check ((← loadU64 (AccountView.dataPtr p) 0) == tag)

def headers (o m c pid : Ptr) : SolanaM Unit := do
  requireSigner o
  requireNonDup m Err.illegalOwner
  record m pid 162 0x30a1c450c38e1198
  let slots ← loadU32 (AccountView.dataPtr m) 150
  check ((← AccountView.dataLen m) >= 162 + 96 * slots.toUInt64)
  requireNonDup c 2040
  record c pid 127 0x12de1c2710f6f5cd
  requireWritable c 2000

@[inline] def address (p parent pid lo hi len : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 lo
  storeU64 buf 72 hi
  seed buf 0 (buf+64) len
  seed buf 16 (AccountView.keyPtr parent) 32
  seed buf 32 (AccountView.dataPtr p+74) 4
  seed buf 48 (AccountView.dataPtr p+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+80)) == 0) Err.invalidSeeds
  requireKeyEq (buf+80) (AccountView.keyPtr p) Err.invalidSeeds

def margin (o m : Ptr) : SolanaM Unit := do
  let d := AccountView.dataPtr m
  requireKeyEq (d+42) (AccountView.keyPtr o) 2001
  SolanaM.require ((← loadU8 d 8) == 7 && (← loadU8 d 79) == 2 &&
    (← loadU8 d 78) == 0 && (← loadU8 d 82) == 0) 6006

def active (m c : Ptr) : SolanaM Unit := do
  let d := AccountView.dataPtr c
  requireKeyEq (d+10) (AccountView.keyPtr m) 2001
  SolanaM.require ((← loadU8 d 8) == 7 && (← loadU8 d 118) == 1) 6005

def authorize (o m c pid : Ptr) : SolanaM Unit := do
  address m o pid 0x6e696772616d 0 6
  margin o m
  address c m pid 0x706f74736b636162 0x7061635f 12
  active m c

@[noinline] def emit (m d k : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 240
  seed p 0 (p+16) 222
  storeU64 (p+16) 0 0xc807ccc5e2bb402d
  storeU8 (p+16) 8 7
  memcpy (p+16+9) (m+10) 32
  memcpy (p+16+41) (d+74) 4
  memcpy (p+16+45) k 32
  memcpy (p+16+77) (d+10) 64
  memcpy (p+16+141) (m+42) 32
  memcpy (p+16+173) (d+119) 8
  memcpy (p+16+181) (d+118) 1
  memcpy (p+16+182) (d+78) 40
  sysLogData p 1

def write (d deadline next : Ptr) : SolanaM Unit := do
  storeU64 d 110 deadline
  storeU8 d 118 1
  storeU64 d 119 next

def change (m d k now : Ptr) : SolanaM Unit := do
  let prior ← loadU64 d 110
  let delay ← loadU64 d 102
  let seq ← loadU64 d 119
  SolanaM.require (prior == 0 && now <= 0x7fffffffffffffff &&
    delay > 0 && delay <= 0x7fffffffffffffff - now) 6038
  SolanaM.require (seq != 0xffffffffffffffff) 6010
  write d (now+delay) (seq+1)
  emit m d k

@[noinline] def request (m c : Ptr) : SolanaM Unit := do
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  change (AccountView.dataPtr m) (AccountView.dataPtr c) (AccountView.keyPtr c)
    (← loadU64 clock 32)

/-- Surplus accounts always fail. Only slot two is mutable in this context. -/
def extra (cursor remaining : Ptr) : SolanaM Unit := do
  if h : remaining = 0 then
    SolanaM.fail 6000
  else
    let next ← AccountView.nextCursor cursor
    SolanaM.require ((← rawLoadU8 next) != 2) 2040
    extra next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one];omega)

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (o,m,c,ix,pid) ← Input.parse3 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  SolanaM.require ((← loadU64 ix.ptr 0) == 0x16a1fc4e9a76d549) Err.invalidInstructionData
  headers o m c pid
  authorize o m c pid
  if count == 3 then request m c
  else
    SolanaM.require (count <= 255) 6000
    extra c (count-3).toUInt8.toUInt64

end Program.BackstopExit
