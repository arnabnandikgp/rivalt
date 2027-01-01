import AdlPermitAccounts

namespace Program.DefaultPendingAccounts
open LeanSVM Owner
open AccountView (keyPtr ownerPtr dataPtr dataLen)
open MarketReserves (record)
open AdlPermitAccounts (derive margin isolated layout execution)

@[noinline] def publicRows (g d m st risk pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireWritable g Err.missingRequiredSignature
  record d pid 82 0x1b7329923fe7bfa7
  record m pid 83 0x9ac6e30037d5bedb
  record st pid 51 0xc2a4605fd77b7d00
  record risk pid 243 0x0daa795200b17e82
  check ((← loadU8 (dataPtr risk) 242) <= 1)
  requireWritable risk 2000

@[noinline] def privateRows (ma ip l r pid : Ptr) : SolanaM Unit := do
  record ma pid 162 0x30a1c450c38e1198
  check (162 + (← loadU32 (dataPtr ma) 150).toUInt64 * 96 <= (← dataLen ma))
  record ip pid 157 0x3e53b672c047a967
  record l pid 64 0xd6f0d82b7c842afb
  record r pid 124 0xa82d6fe0ceb6c985

@[noinline] def destination (dst sys : Ptr) : SolanaM Unit := do
  requireNonDup dst 2040
  let k ← rawLoadU8 sys
  requireNonDup sys (if k == 0 || k == 4 || k == 9 then 2040 else 2007)
  PrefundFee.system sys

@[noinline] def allocate (g d m dst sys pid ix : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x5f746c7561666564
  storeU32 buf 153 0x65736163
  seed buf 0 (buf+145) 12
  seed buf 16 (keyPtr d) 32
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (ix+8) 8
  MarketReserves.allocate g dst sys pid pid 198 buf 4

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

@[inline] def parents (d m st risk ma ip l r pid : Ptr) : SolanaM Unit := do
  ProducerEnroll.domain d pid
  JournalOpen.market d m pid
  state m st pid
  snapshot d m risk pid
  margin d ma pid
  isolated m ma ip pid
  layout d m l pid
  execution d m ip r pid

end Program.DefaultPendingAccounts
