import ReceiptMaterial
import CohortCloseCreate

namespace Program.CohortCloseAccounts
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open AdlPermitAccounts (derive)
open MarketReserves (record)

@[inline] def writer (k : UInt8) :=
  k == 0 || k == 3 || k == 6 || k == 7 || k == 9 || k == 10 || k == 11 ||
  k == 16 || k == 17 || k == 18 || k == 20 || k == 21

@[noinline] def readOnly (acc : Ptr) : SolanaM Unit := do
  let k ← rawLoadU8 acc
  requireNonDup acc (if writer k then 2040 else
    if k == 5 || k == 8 then Err.uninitializedAccount else
    if k == 4 || k == 12 then Err.illegalOwner else Err.invalidAccountData)

@[inline] def distinct (payer d m i mint a v l x w pool j tok st risk layout ma ip ex c r g sys : Ptr) :
    SolanaM Unit := do
  requireNonDup payer 2040
  requireSigner payer
  requireWritable payer 2000
  readOnly d
  readOnly m
  requireNonDup i 2040
  requireNonDup mint (if writer (← rawLoadU8 mint) then 2040 else Err.illegalOwner)
  requireNonDup a (if writer (← rawLoadU8 a) then 2040 else Err.invalidSeeds)
  requireNonDup v 2040
  requireNonDup l 2040
  requireNonDup x (if writer (← rawLoadU8 x) then 2040 else Err.invalidSeeds)
  requireNonDup w 2040
  requireNonDup pool 2040
  requireNonDup j 2040
  requireNonDup tok (if writer (← rawLoadU8 tok) then 2040 else 2007)
  readOnly st
  readOnly risk
  readOnly layout
  requireNonDup ma 2040
  requireNonDup ip 2040
  requireNonDup ex 2040
  readOnly c
  requireNonDup r 2040
  requireNonDup g 2040
  let k ← rawLoadU8 sys
  requireNonDup sys (if writer k then 2040 else if k == 12 then Err.incorrectProgramId else 2007)
  PrefundFee.system sys

@[noinline] def markets (st risk layout pid : Ptr) : SolanaM Unit := do
  record st pid 51 0xc2a4605fd77b7d00
  record risk pid 243 0x0daa795200b17e82
  check ((← loadU8 (dataPtr risk) 242) <= 1)
  record layout pid 64 0xd6f0d82b7c842afb

@[noinline] def receiver (ma ip ex c pid : Ptr) : SolanaM Unit := do
  record ma pid 162 0x30a1c450c38e1198
  check (162 + (← loadU32 (dataPtr ma) 150).toUInt64 * 96 <= (← AccountView.dataLen ma))
  record ip pid 157 0x3e53b672c047a967
  record ex pid 124 0xa82d6fe0ceb6c985
  record c pid 127 0x12de1c2710f6f5cd
  requireWritable ma 2000
  requireWritable ip 2000
  requireWritable ex 2000

@[noinline] def state (m st pid : Ptr) : SolanaM Unit := do
  let a := dataPtr st
  let buf ← stackAlloc 88
  storeU64 buf 48 0x65746174736d
  seed buf 0 (buf+48) 6
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 (a+9) 1
  derive st pid buf 3 (buf+56)
  requireKeyEq (a+10) (keyPtr m) 2003
  let status ← loadU8 a 50
  SolanaM.require ((← loadU8 a 8) == 7 && (status == 2 || status == 3)) 6007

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
  requireKeyEq (a+11) (keyPtr d) 2003
  requireKeyEq (a+43) (keyPtr m) 2003
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 75) == (← loadU32 (dataPtr m) 42)) 6004

@[noinline] def margin (d ma pid : Ptr) : SolanaM Unit := do
  OrderStart.marginKey ma pid
  let a := dataPtr ma
  requireKeyEq (a+10) (keyPtr d) 2003
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 79) == 2 && (← loadU8 a 78) == 0 && (← loadU8 a 82) == 0 &&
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
  requireKeyEq (a+10) (keyPtr ma) 2003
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
  requireKeyEq (a+10) (keyPtr d) 2003
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU32 a 42) == (← loadU32 (dataPtr m) 42)) 6021

@[noinline] def execution (d ip r pid : Ptr) : SolanaM Unit := do
  let a := dataPtr r
  let buf ← stackAlloc 88
  storeU32 buf 48 0x63657865
  seed buf 0 (buf+48) 4
  seed buf 16 (keyPtr ip) 32
  seed buf 32 (a+9) 1
  derive r pid buf 3 (buf+56)
  requireKeyEq (a+42) (keyPtr d) 2003
  requireKeyEq (a+10) (keyPtr ip) 6023
  SolanaM.require ((← loadU8 a 8) == 7) 6023


@[noinline] def capacity (m ma ip c pid : Ptr) : SolanaM Unit := do
  let a := dataPtr c
  let buf ← stackAlloc 112
  storeU64 buf 64 0x706f74736b636162
  storeU64 buf 72 0x7061635f
  seed buf 0 (buf+64) 12
  seed buf 16 (keyPtr ma) 32
  seed buf 32 (dataPtr m+42) 4
  seed buf 48 (a+9) 1
  derive c pid buf 4 (buf+80)
  requireKeyEq (a+10) (keyPtr ma) 6005
  requireKeyEq (a+42) (keyPtr ip) 6005
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 118) == 1 &&
    (← loadU32 a 74) == (← loadU32 (dataPtr m) 42)) 6005

@[inline] def prepare (payer d m i mint a v l x w pool j tok st risk ly ma ip ex c r g sys pid ix len : Ptr) :
    SolanaM Unit := do
  distinct payer d m i mint a v l x w pool j tok st risk ly ma ip ex c r g sys
  TopUpInsurance.records d m i pid
  TopUpInsurance.assets mint v w tok
  FlatDefaultAccounts.ledgers l pool j pid
  markets st risk ly pid
  receiver ma ip ex c pid
  TopUpInsurance.parents d m mint pid
  TopUpInsurance.reserve m i mint a v pid
  SweepFees.ledger d l pid
  SweepFees.vault d mint x w pid
  TopUpInsurance.accounts x mint a v w
  FlatDefaultAccounts.settlement d m pool pid
  FlatDefaultAccounts.journal d m i j pid
  CohortCloseCreate.pair payer d r g sys pid ix
  state m st pid
  snapshot d m risk pid
  layout d m ly pid
  margin d ma pid
  isolated m ma ip pid
  execution d ip ex pid
  capacity m ma ip c pid
  SolanaM.require (len >= 84) Err.invalidInstructionData

end Program.CohortCloseAccounts
