import ReceiptFinal
import AdlPermitWitness
import LaneEndResidual

namespace Program.ReceiptMaterialAccounts
open LeanSVM Owner
open AccountView (keyPtr dataPtr dataLen)
open MarketReserves (record)

/-- One extra writable residual is required exactly for a trader. -/
@[inline] def markers (d m ma ip rec l r g res count : Ptr) : SolanaM Unit := do
  requireNonDup d Err.invalidAccountData
  requireNonDup m Err.invalidAccountData
  requireNonDup ma 2040
  requireNonDup ip 2040
  requireNonDup rec 2040
  requireNonDup l 2040
  let k ← rawLoadU8 r
  requireNonDup r (if k >= 2 then 2040 else Err.invalidAccountData)
  requireNonDup g 2040
  if count == 9 then
    let a ← rawLoadU8 res
    requireNonDup res (if a >= 2 && a != 6 then 2040 else 6002)

@[noinline] def headers (d m ma ip rec l pid : Ptr) : SolanaM Unit := do
  record d pid 82 0x1b7329923fe7bfa7
  record m pid 83 0x9ac6e30037d5bedb
  record ma pid 162 0x30a1c450c38e1198
  check (162 + (← loadU32 (dataPtr ma) 150).toUInt64 * 96 <= (← dataLen ma))
  requireWritable ma 2000
  record ip pid 157 0x3e53b672c047a967
  requireWritable ip 2000
  record rec pid 124 0xa82d6fe0ceb6c985
  requireWritable rec 2000
  record l pid 76 0x9b8205a5585c3a7f
  requireWritable l 2000

@[noinline] def history (ma rec r : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 ma 79) <= 2) 6002
  SolanaM.require ((← loadU8 rec 81) == 1 && (← loadU16 rec 79) == (← loadU16 r 78) &&
    (← loadU8 rec 82) == (← loadU8 r 80) && (← loadU64 rec 83) == (← loadU64 r 81) &&
    (← loadU8 rec 91) == (← loadU8 r 89) && (← loadU64 rec 92) == (← loadU64 r 90) &&
    (← loadU64 rec 100) == (← loadU64 r 98)) 6023

@[inline] def find (m pid : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 128
  storeU64 buf 64 0x725f726564617274
  storeU64 buf 72 0x6c617564697365
  storeU16 buf 80 0
  seed buf 0 (buf+64) 15
  seed buf 16 (m+10) 32
  seed buf 32 (m+42) 32
  seed buf 48 (buf+80) 2
  check ((← tryFindProgramAddress buf 4 pid (buf+88) (buf+120)) == 0)
  return buf+88

@[noinline] def residual (m res pid : Ptr) : SolanaM Unit := do
  let addr ← find m pid
  requireKeyEq (keyPtr res) addr 6002
  requireWritable res 6028
  let a ← LaneEndResidual.read res pid 100 0x0e0fb2e4ecaecd73
  requireKeyEq (a+10) (m+10) 6002
  requireKeyEq (a+42) (m+42) 6002
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU16 a 74) == 0) 6002

@[noinline] def tail (ma ip res pid count : Ptr) : SolanaM Unit := do
  if (← loadU8 ma 79) == 0 then
    SolanaM.require ((← loadU64 ip 149) == 0) 6006
    SolanaM.require (count == 9) 6002
    residual ma res pid
  else
    SolanaM.require (count == 8) 6028

@[inline] def prepare (d m ma ip rec l r g res count pid : Ptr) : SolanaM Unit := do
  markers d m ma ip rec l r g res count
  headers d m ma ip rec l pid
  ReceiptFinalAccounts.historical r g pid
  ProducerEnroll.domain d pid
  JournalOpen.market d m pid
  AdlPermitAccounts.margin d ma pid
  AdlPermitAccounts.isolated m ma ip pid
  AdlPermitAccounts.execution d m ip rec pid
  SweepFees.ledger d l pid
  ReceiptFinalAccounts.receipt r pid
  ReceiptFinalAccounts.progress r g pid
  ReceiptFinalAccounts.link d m r g
  history (dataPtr ma) (dataPtr rec) (dataPtr r)
  AdlPermitWitness.checkLeg (dataPtr ip)
  tail (dataPtr ma) (dataPtr ip) res pid count

end Program.ReceiptMaterialAccounts
