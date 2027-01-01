import AdlPermitAccounts
import SweepFees

/-! Local unified account path. Read compact markers before account data.
The case identifies the market epoch, not necessarily the current margin.
The handler checks the latter independently. -/
namespace Program.FlatDefaultAccounts
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open MarketReserves (record)
open AdlPermitAccounts (derive)

@[inline] def mutableIndex (k : UInt8) :=
  k == 4 || k == 5 || k == 7 || k == 8 || k == 11 || k == 12 || k == 14 || k == 15 || k == 16

@[inline] def original (p code : Ptr) : SolanaM Unit := do
  let k ← rawLoadU8 p
  requireNonDup p (if mutableIndex k then 2040 else code)

@[inline] def client (d m st risk ma ip layout r : Ptr) : SolanaM Unit := do
  requireNonDup d Err.invalidAccountData
  requireNonDup m Err.invalidAccountData
  requireNonDup st Err.invalidAccountData
  requireNonDup risk Err.invalidAccountData
  requireNonDup ma 2040
  requireNonDup ip 2040
  original layout Err.invalidAccountData
  requireNonDup r 2040

@[noinline] def reserves (i mint a v l x w : Ptr) : SolanaM Unit := do
  requireNonDup i 2040
  original mint Err.illegalOwner
  original a Err.invalidSeeds
  requireNonDup v 2040
  requireNonDup l 2040
  original x Err.invalidSeeds
  requireNonDup w 2040

@[noinline] def tail (pool j e tok : Ptr) : SolanaM Unit := do
  requireNonDup pool 2040
  requireNonDup j 2040
  let k ← rawLoadU8 e
  original e (if k == 10 || k == 13 then Err.uninitializedAccount else
    if k == 9 then Err.illegalOwner else Err.invalidAccountData)
  original tok 2007

@[noinline] def riskRecords (st risk ma ip r pid : Ptr) : SolanaM Unit := do
  record st pid 51 0xc2a4605fd77b7d00
  record risk pid 243 0x0daa795200b17e82
  check ((← loadU8 (dataPtr risk) 242) <= 1)
  requireWritable ma 2000
  requireWritable ip 2000
  requireWritable r 2000

@[noinline] def ledgers (l pool j pid : Ptr) : SolanaM Unit := do
  record l pid 76 0x9b8205a5585c3a7f
  requireWritable l 2000
  record pool pid 88 0x51b763cb3a2c481a
  requireWritable pool 2000
  record j pid 204 0x94bbb0cb5d3e1bf2
  requireWritable j 2000

@[noinline] def state (m st pid : Ptr) : SolanaM Unit := do
  let a := dataPtr st
  let buf ← stackAlloc 88
  storeU64 buf 48 0x65746174736d
  seed buf 0 (buf+48) 6
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 (a+9) 1
  derive st pid buf 3 (buf+56)
  requireKeyEq (a+10) (keyPtr m) 2001
  let status ← loadU8 a 50
  SolanaM.require ((← loadU8 a 8) == 7 && status >= 2) 6007

@[noinline] def snapshot (d m risk pid : Ptr) : SolanaM Unit := do
  let a := dataPtr risk
  let buf ← stackAlloc 112
  storeU64 buf 64 0x616e735f6b736972
  storeU8 buf 72 112
  seed buf 0 (buf+64) 9
  seed buf 16 (dataPtr d+10) 2
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (a+9) 1
  derive risk pid buf 4 (buf+80)
  requireKeyEq (a+11) (keyPtr d) 2001
  requireKeyEq (a+43) (keyPtr m) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 75) == (← loadU32 (dataPtr m) 42)) 6004

@[noinline] def evidence (d m risk e pid ix : Ptr) : SolanaM Unit := do
  let a := dataPtr e
  let buf ← stackAlloc 128
  storeU64 buf 80 0x5f746c7561666564
  storeU32 buf 88 0x65736163
  seed buf 0 (buf+80) 12
  seed buf 16 (keyPtr d) 32
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (ix+8) 8
  seed buf 64 (a+9) 1
  derive e pid buf 5 (buf+96)
  requireKeyEq (a+10) (keyPtr d) 2001
  let revision ← loadU64 (dataPtr risk) 214
  let original ← loadU64 a 54
  let status ← loadU8 (dataPtr risk) 213
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 42) == (← loadU32 (dataPtr m) 42) &&
    (← loadU64 a 46) == (← loadU64 ix 8) &&
    ((status == 1 && original == revision) ||
      (status == 2 && original != 0xffffffffffffffff && original+1 == revision))) 6034

@[noinline] def settlement (d m pool pid : Ptr) : SolanaM Unit := do
  let a := dataPtr pool
  let buf ← stackAlloc 104
  storeU64 buf 64 0x656c74746573
  seed buf 0 (buf+64) 6
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 (buf+70) 2
  seed buf 48 (a+9) 1
  derive pool pid buf 4 (buf+72)
  requireKeyEq (a+10) (keyPtr d) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 42) == (← loadU32 (dataPtr m) 42) &&
    (← loadU16 a 46) == 0) 6004

@[noinline] def journal (d m i j pid : Ptr) : SolanaM Unit := do
  let a := dataPtr j
  let buf ← stackAlloc 128
  storeU64 buf 80 0x72756f6a5f736e69
  storeU64 buf 88 0x6c616e
  seed buf 0 (buf+80) 11
  seed buf 16 (keyPtr d) 32
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (buf+91) 2
  seed buf 64 (a+9) 1
  derive j pid buf 5 (buf+96)
  requireKeyEq (a+10) (keyPtr d) 2001
  requireKeyEq (a+42) (keyPtr m) 2001
  requireKeyEq (a+74) (keyPtr i) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU16 a 106) == 0) 6004

@[inline] def prepare (d m st risk ma ip layout r i mint a v l x w pool j e tok pid ix : Ptr) :
    SolanaM Unit := do
  client d m st risk ma ip layout r
  reserves i mint a v l x w
  tail pool j e tok
  TopUpInsurance.records d m i pid
  riskRecords st risk ma ip r pid
  AdlPermitAccounts.privateRows e ma ip layout r pid
  TopUpInsurance.assets mint v w tok
  ledgers l pool j pid
  TopUpInsurance.parents d m mint pid
  state m st pid
  snapshot d m risk pid
  AdlPermitAccounts.margin d ma pid
  AdlPermitAccounts.isolated m ma ip pid
  AdlPermitAccounts.layout d m layout pid
  AdlPermitAccounts.execution d m ip r pid
  TopUpInsurance.reserve m i mint a v pid
  SweepFees.ledger d l pid
  SweepFees.vault d mint x w pid
  TopUpInsurance.accounts x mint a v w
  settlement d m pool pid
  journal d m i j pid
  evidence d m risk e pid ix

end Program.FlatDefaultAccounts
