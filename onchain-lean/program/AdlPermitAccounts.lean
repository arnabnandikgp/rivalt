import MarketReserves
import JournalOpen
import OrderStart

/-! Static identities for the local unified risk and default accounts.
All account reads use the declared role, even when two accounts share an owner. -/
namespace Program.AdlPermitAccounts
open LeanSVM Owner
open AccountView (keyPtr ownerPtr dataPtr nextCursor isExecutable dataLen)
open MarketReserves (record)

@[noinline] def publicRows (g d m st role risk pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireWritable g Err.missingRequiredSignature
  record d pid 82 0x1b7329923fe7bfa7
  record m pid 83 0x9ac6e30037d5bedb
  record st pid 51 0xc2a4605fd77b7d00
  record role pid 88 0x9afdf9e918c5db2e
  record risk pid 243 0x0daa795200b17e82
  check ((← loadU8 (dataPtr risk) 242) <= 1)

@[noinline] def privateRows (e ma ip l r pid : Ptr) : SolanaM Unit := do
  record e pid 198 0x1a9593cbca88e89e
  record ma pid 162 0x30a1c450c38e1198
  check (162 + (← loadU32 (dataPtr ma) 150).toUInt64 * 96 <= (← dataLen ma))
  record ip pid 157 0x3e53b672c047a967
  record l pid 64 0xd6f0d82b7c842afb
  record r pid 124 0xa82d6fe0ceb6c985

@[noinline] def destination (dst sys : Ptr) : SolanaM Unit := do
  requireNonDup dst 2040
  let k ← rawLoadU8 sys
  requireNonDup sys (if k == 0 || k == 11 then 2040 else 2007)
  PrefundFee.system sys

@[noinline] def allocate (g role e dst sys pid ix : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x687475615f6c6461
  seed buf 0 (buf+145) 8
  seed buf 16 (keyPtr e) 32
  seed buf 32 (keyPtr role) 32
  seed buf 48 (ix+8) 8
  MarketReserves.allocate g dst sys pid pid 208 buf 4

@[inline] def derive (acc pid buf n out : Ptr) : SolanaM Unit := do
  SolanaM.require ((← createProgramAddress buf n pid out) == 0) Err.invalidSeeds
  requireKeyEq out (keyPtr acc) Err.invalidSeeds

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
  SolanaM.require ((← loadU8 a 8) == 7 && (status == 2 || status == 3)) 6007

@[noinline] def guardian (g d m role pid : Ptr) : SolanaM Unit := do
  let a := dataPtr role
  let buf ← stackAlloc 136
  storeU32 buf 96 0x656c6f72
  storeU8 buf 100 2
  seed buf 0 (buf+96) 4
  seed buf 16 (dataPtr d+10) 2
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (buf+100) 1
  seed buf 64 (keyPtr g) 32
  seed buf 80 (a+9) 1
  derive role pid buf 6 (buf+104)
  requireKeyEq (a+10) (keyPtr d) 2001
  requireKeyEq (a+42) (keyPtr g) 6001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 78) == 2 &&
    (← loadU32 a 74) == (← loadU32 (dataPtr m) 42) && (← loadU8 a 87) == 1) 6001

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
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 75) == (← loadU32 (dataPtr m) 42) &&
    (← loadU8 a 213) == 1) 6020

@[noinline] def evidence (d m risk e pid : Ptr) : SolanaM Unit := do
  let a := dataPtr e
  let buf ← stackAlloc 128
  storeU64 buf 80 0x5f746c7561666564
  storeU32 buf 88 0x65736163
  seed buf 0 (buf+80) 12
  seed buf 16 (keyPtr d) 32
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (dataPtr risk+222) 8
  seed buf 64 (a+9) 1
  derive e pid buf 5 (buf+96)
  requireKeyEq (a+10) (keyPtr d) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 42) == (← loadU32 (dataPtr m) 42) &&
    (← loadU64 a 46) == (← loadU64 (dataPtr risk) 222) &&
    (← loadU64 a 54) == (← loadU64 (dataPtr risk) 214)) 6034

@[noinline] def margin (d ma pid : Ptr) : SolanaM Unit := do
  OrderStart.marginKey ma pid
  let a := dataPtr ma
  requireKeyEq (a+10) (keyPtr d) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 78) == 0 && (← loadU8 a 82) == 0 &&
    (← loadU16 a 80) == 0) 6006

@[noinline] def isolated (m ma ip pid : Ptr) : SolanaM Unit := do
  let a := dataPtr ip
  let buf ← stackAlloc 120
  storeU32 buf 80 0x6f7369
  seed buf 0 (buf+80) 3
  seed buf 16 (keyPtr ma) 32
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (a+42) 2
  seed buf 64 (a+9) 1
  derive ip pid buf 5 (buf+88)
  requireKeyEq (a+10) (keyPtr ma) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 44) == 0 &&
    (← loadU32 a 53) == (← loadU32 (dataPtr m) 42)) 6005

@[noinline] def layout (d m l pid : Ptr) : SolanaM Unit := do
  let a := dataPtr l
  let buf ← stackAlloc 96
  storeU64 buf 48 0x79616c5f6b736972
  storeU32 buf 56 0x74756f
  seed buf 0 (buf+48) 11
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 (a+9) 1
  derive l pid buf 3 (buf+64)
  requireKeyEq (a+10) (keyPtr d) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 42) == (← loadU32 (dataPtr m) 42)) 6021

@[noinline] def execution (d m ip r pid : Ptr) : SolanaM Unit := do
  let a := dataPtr r
  let buf ← stackAlloc 88
  storeU32 buf 48 0x63657865
  seed buf 0 (buf+48) 4
  seed buf 16 (keyPtr ip) 32
  seed buf 32 (a+9) 1
  derive r pid buf 3 (buf+56)
  requireKeyEq (a+42) (keyPtr d) 2001
  requireKeyEq (a+10) (keyPtr ip) 6023
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 74) == 0 &&
    (← loadU32 a 75) == (← loadU32 (dataPtr m) 42)) 6023

@[inline] def parents (g d m st role risk e ma ip l r pid : Ptr) : SolanaM Unit := do
  ProducerEnroll.domain d pid
  JournalOpen.market d m pid
  state m st pid
  guardian g d m role pid
  snapshot d m risk pid
  evidence d m risk e pid
  margin d ma pid
  isolated m ma ip pid
  requireKeyEq (dataPtr e+62) (keyPtr ip) 6034
  layout d m l pid
  execution d m ip r pid

end Program.AdlPermitAccounts
