import FlatDefault

namespace Program.ReceiptFinalAccounts
open LeanSVM Owner
open AccountView (keyPtr dataPtr)
open AdlPermitAccounts (derive)
open MarketReserves (record)

@[inline] def mutableIndex (k : UInt8) := SweepFees.mutableIndex k || k == 10

@[inline] def remaining (l x w pool j tok r g : Ptr) : SolanaM Unit := do
  requireNonDup l 2040
  requireNonDup x (if mutableIndex (← rawLoadU8 x) then 2040 else Err.invalidSeeds)
  requireNonDup w 2040
  requireNonDup pool 2040
  requireNonDup j 2040
  requireNonDup tok (if mutableIndex (← rawLoadU8 tok) then 2040 else 2007)
  let k ← rawLoadU8 r
  requireNonDup r (if mutableIndex k then 2040 else
    if k == 4 || k == 7 then Err.uninitializedAccount else
    if k == 3 || k == 11 then Err.illegalOwner else Err.invalidAccountData)
  requireNonDup g 2040

@[noinline] def historical (r g pid : Ptr) : SolanaM Unit := do
  record r pid 370 0xce0df12a564da44a
  record g pid 103 0x261d9ad26fda9fd7
  check ((← loadU8 (dataPtr g) 94) <= 1)
  requireWritable g 2000

@[noinline] def receipt (r pid : Ptr) : SolanaM Unit := do
  let a := dataPtr r
  let buf ← stackAlloc 152
  storeU64 buf 112 0x74706965636572
  seed buf 0 (buf+112) 7
  seed buf 16 (a+10) 32
  seed buf 32 (a+46) 32
  seed buf 48 (a+89) 1
  seed buf 64 (a+90) 8
  seed buf 80 (a+98) 8
  seed buf 96 (a+9) 1
  derive r pid buf 7 (buf+120)
  SolanaM.require ((← loadU8 a 8) == 7) 6004

@[noinline] def progress (r g pid : Ptr) : SolanaM Unit := do
  let a := dataPtr g
  let buf ← stackAlloc 96
  storeU64 buf 48 0x5f74706965636572
  storeU64 buf 56 0x656c74746573
  seed buf 0 (buf+48) 14
  seed buf 16 (keyPtr r) 32
  seed buf 32 (a+9) 1
  derive g pid buf 3 (buf+64)
  requireKeyEq (a+10) (keyPtr r) 2001
  SolanaM.require ((← loadU8 a 8) == 7) 6004

@[noinline] def link (d m r g : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr r+10) (keyPtr d) 6002
  SolanaM.require ((← loadU32 (dataPtr r) 42) == (← loadU32 (dataPtr m) 42)) 6002
  SolanaM.require ((← loadU8 (dataPtr g) 94) == 0) 6023

@[inline] def prepare (d m i mint a v l x w pool j tok r g pid : Ptr) : SolanaM Unit := do
  SweepFees.markers d m i mint a v
  remaining l x w pool j tok r g
  TopUpInsurance.records d m i pid
  TopUpInsurance.assets mint v w tok
  FlatDefaultAccounts.ledgers l pool j pid
  historical r g pid
  TopUpInsurance.parents d m mint pid
  TopUpInsurance.reserve m i mint a v pid
  SweepFees.ledger d l pid
  SweepFees.vault d mint x w pid
  TopUpInsurance.accounts x mint a v w
  FlatDefaultAccounts.settlement d m pool pid
  FlatDefaultAccounts.journal d m i j pid
  receipt r pid
  progress r g pid
  link d m r g

end Program.ReceiptFinalAccounts
