import MarketReserves
import Cash

/-! Schema-7 external insurance funding. The funder signs for the source.
No clearing cash ledger, draw budget, receipt or settlement lane participates. -/
namespace Program.TopUpInsurance
open LeanSVM Owner
open AccountView (keyPtr ownerPtr dataPtr nextCursor dataLen)

@[noinline] def fixed (g d m i : Ptr) : SolanaM Unit := do
  requireSigner g
  requireNonDup d Err.illegalOwner
  requireNonDup m (if (← rawLoadU8 m) == 0 then Err.illegalOwner else Err.invalidAccountData)
  requireNonDup i 2040

@[noinline] def remaining (mint a v w tok : Ptr) : SolanaM Unit := do
  requireNonDup mint (if (← rawLoadU8 mint) == 3 then 2040 else Err.illegalOwner)
  SolanaM.require ((← rawLoadU8 a) != 3) 2040
  SolanaM.require ((← rawLoadU8 a) != 0) Err.invalidSeeds
  requireNonDup v 2040
  requireNonDup w 2040
  let k ← rawLoadU8 tok
  requireNonDup tok (if k == 3 || k == 6 || k == 7 then 2040 else 2007)

@[noinline] def records (d m i pid : Ptr) : SolanaM Unit := do
  MarketReserves.record d pid 82 0x1b7329923fe7bfa7
  MarketReserves.record m pid 83 0x9ac6e30037d5bedb
  MarketReserves.record i pid 92 0xe1970b03a7939a88
  requireWritable i 2000

@[noinline] def asset (acc tok : Ptr) : SolanaM Unit := do
  requireWritable acc 2000
  requireKeyEq (ownerPtr acc) (keyPtr tok) Err.illegalOwner
  let size ← dataLen acc
  SolanaM.require (size >= 165) Err.accountDataTooSmall
  check (size == 165)
  SolanaM.require ((← loadU8 (dataPtr acc) 108) != 0) Err.uninitializedAccount

@[noinline] def assets (mint v w tok : Ptr) : SolanaM Unit := do
  MarketReserves.tokenCheck tok
  requireKeyEq (ownerPtr mint) (keyPtr tok) Err.illegalOwner
  check ((← dataLen mint) == 82)
  asset v tok
  asset w tok

@[noinline] def parents (d m mint pid : Ptr) : SolanaM Unit := do
  ProducerEnroll.domain d pid
  FeeOpen.address m pid
  requireKeyEq (dataPtr m+10) (keyPtr d) 2001
  SolanaM.require ((← loadU8 (dataPtr m) 8) == 7) 6004
  requireKeyEq (dataPtr d+12) (keyPtr mint) 6003

@[inline] def derive (m acc pid b tag width : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 tag
  seed buf 0 (buf+48) width
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 b 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (keyPtr acc) Err.invalidSeeds

@[noinline] def vault (m i mint v pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x6c7561765f736e69
  storeU64 buf 72 0x74
  seed buf 0 (buf+64) 9
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 (keyPtr mint) 32
  seed buf 48 (dataPtr i+74) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+80)) == 0) Err.invalidSeeds
  requireKeyEq (buf+80) (keyPtr v) Err.invalidSeeds

@[noinline] def reserve (m i mint a v pid : Ptr) : SolanaM Unit := do
  derive m i pid (dataPtr i+9) 0x736e69 3
  requireKeyEq (dataPtr i+10) (keyPtr m) 2001
  SolanaM.require ((← loadU8 (dataPtr i) 8) == 7) 6004
  derive m a pid (dataPtr i+75) 0x687475615f736e69 8
  vault m i mint v pid
  requireKeyEq (dataPtr i+42) (keyPtr v) 6013

@[noinline] def accounts (g mint a v w : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr v) (keyPtr mint)
  requireKeyEq (dataPtr v+32) (keyPtr a)
  requireKeyEq (dataPtr w) (keyPtr mint)
  requireKeyEq (dataPtr w+32) (keyPtr g)

def excess (cursor count : Ptr) : SolanaM Unit := do
  if h : count = 0 then
    SolanaM.fail 6000
  else
    let next ← nextCursor cursor
    let k ← rawLoadU8 next
    SolanaM.require (!(k == 3 || k == 6 || k == 7)) 2040
    excess next (count-1)
termination_by count.toNat
decreasing_by
  have nz : count.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (count - 1).toNat < count.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

@[noinline] def limit (before funded n : Ptr) : SolanaM Unit := do
  SolanaM.require (n > 0 && before >= funded) 6013
  SolanaM.require (funded <= Cash.cap && n <= Cash.cap - funded) 6009
  SolanaM.require (n <= 0xffffffffffffffff - before) 6010

@[noinline] def credit (i v w before source funded n : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 (dataPtr v) 64) == before+n) 6013
  SolanaM.require (source >= n && (← loadU64 (dataPtr w) 64) == source-n) 6013
  storeU64 (dataPtr i) 76 (funded+n)
  bump (dataPtr i) 84

@[noinline] def event (g m i v n : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 128
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 109
  storeU64 e 0 0xce21388a5017489e
  storeU8 e 8 7
  storeU64 e 9 (← getClockSlot)
  storeU32 e 17 (← loadU32 (dataPtr m) 42)
  memcpy (e+21) (keyPtr g) 32
  memcpy (e+53) (keyPtr v) 32
  storeU64 e 85 n
  storeU64 e 93 (← loadU64 (dataPtr i) 76)
  storeU64 e 101 (← loadU64 (dataPtr i) 84)
  sysLogData buf 1

@[inline] def transfer (g m i mint v w tok n : Ptr) : SolanaM Unit := do
  let before ← loadU64 (dataPtr v) 64
  let source ← loadU64 (dataPtr w) 64
  let funded ← loadU64 (dataPtr i) 76
  limit before funded n
  Cash.issue tok w mint v g n 0 0
  credit i v w before source funded n
  event g m i v n

@[noinline] def parse (input pid n count : Ptr) : SolanaM Unit := do
  let g := Input.firstAccount input
  let d ← nextCursor g
  let m ← nextCursor d
  let i ← nextCursor m
  let mint ← nextCursor i
  let auth ← nextCursor mint
  let v ← nextCursor auth
  let w ← nextCursor v
  let tok ← nextCursor w
  fixed g d m i
  remaining mint auth v w tok
  records d m i pid
  assets mint v w tok
  let a ← MarketReserves.resolve auth d m i mint
  parents d m mint pid
  reserve m i mint a v pid
  accounts g mint a v w
  if count == 9 then transfer g m i mint v w tok n else excess tok (count-9)

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 16) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  SolanaM.require (tag == 0x6e3147a3c76dbea5) Err.invalidInstructionData
  SolanaM.require (count >= 9) Err.notEnoughAccountKeys
  let n ← rawLoadU64 (after+16)
  parse input (after+8+len) n count

end Program.TopUpInsurance
