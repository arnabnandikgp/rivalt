import LaneEnd
import ProducerEnroll

namespace Program.LaneStartAccess
open LeanSVM Owner

@[noinline] def newPosition (payer dst sys pid ma market : Ptr) : SolanaM UInt8 := do
  ProducerEnroll.fresh dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6f7369
  seed buf 0 (buf+145) 3
  seed buf 16 (AccountView.keyPtr ma) 32
  seed buf 32 (AccountView.dataPtr market+42) 4
  seed buf 48 (buf+148) 2
  let b ← MakerInit.derive dst pid buf 4
  Create.invoke payer dst sys pid 157 buf
  return b

@[noinline] def newLane (payer dst sys pid reg market : Ptr) : SolanaM UInt8 := do
  ProducerEnroll.fresh dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x61635f72656b616d
  storeU32 buf 153 0x70
  seed buf 0 (buf+145) 9
  seed buf 16 (AccountView.dataPtr reg+10) 4
  seed buf 32 (AccountView.dataPtr market+42) 4
  seed buf 48 (buf+154) 2
  let b ← MakerInit.derive dst pid buf 4
  Create.invoke payer dst sys pid 191 buf
  return b

@[noinline] def marketBinding (market ma pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr market
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 (a+42) 4
  seed buf 32 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr market) Err.invalidSeeds
  requireKeyEq (a+10) (AccountView.dataPtr ma+10) 6007
  SolanaM.require ((← loadU8 a 8) == 7) 6007

@[noinline] def identities (owner reg ma market budget pid : Ptr) : SolanaM Unit := do
  LaneEndAccess.registration owner reg ma pid
  MakerExit.margin owner reg ma pid
  SolanaM.require ((← loadU8 (AccountView.dataPtr ma) 78) == 0) 6014
  marketBinding market ma pid
  -- Market and lane carry the same market identifier at offset 42.
  LaneEndAccess.budget budget market pid
  requireKeyEq (AccountView.dataPtr budget+10) (AccountView.keyPtr market) 2001

@[noinline] def linked (reg producer code : Ptr) : SolanaM Unit := do
  requireNonDup producer 2001
  requireNonDup code 2001
  let r := AccountView.dataPtr reg
  requireKeyEq (r+110) (AccountView.keyPtr producer) 2001
  requireKeyEq (r+142) (AccountView.keyPtr code) 2001

@[noinline] def published (a pid n tag : Ptr) : SolanaM Unit := do
  requireNonDup a 6014
  requireKeyEq (AccountView.ownerPtr a) pid 6014
  SolanaM.require (!(← AccountView.isWritable a) && !(← AccountView.isExecutable a) &&
    (← AccountView.dataLen a) == n) 6014
  SolanaM.require ((← loadU64 (AccountView.dataPtr a) 0) == tag &&
    (← loadU8 (AccountView.dataPtr a) 8) == 1) 6014

@[noinline] def bookBinding (reg market pos book : Ptr) : SolanaM Unit := do
  let r := AccountView.dataPtr reg
  let b := AccountView.dataPtr book
  published book (r+110) 619 0xde553e5b23792279
  let buf ← stackAlloc 96
  storeU64 buf 48 0x6b6f6f62
  seed buf 0 (buf+48) 4
  seed buf 16 (r+46) 32
  seed buf 32 (AccountView.keyPtr pos) 32
  SolanaM.require ((← tryFindProgramAddress buf 3 (r+110) (buf+56) (buf+88)) == 0) 6014
  requireKeyEq (buf+56) (AccountView.keyPtr book) 6014
  SolanaM.require ((← loadU8 b 9) == (← loadU8 buf 88) && (← loadU32 b 138) == (← loadU32 r 10)) 6014
  requireKeyEq (b+10) (r+46) 6014
  requireKeyEq (b+42) (r+14) 6014
  requireKeyEq (b+74) (AccountView.keyPtr market) 6014
  requireKeyEq (b+106) (AccountView.keyPtr pos) 6014

@[noinline] def priceBinding (reg book price : Ptr) : SolanaM Unit := do
  let pid := AccountView.dataPtr reg+110
  let a := AccountView.dataPtr price
  published price pid 82 0x4b2724533d7f6b32
  let buf ← stackAlloc 80
  storeU64 buf 32 0x6563697270
  seed buf 0 (buf+32) 5
  seed buf 16 (AccountView.keyPtr book) 32
  SolanaM.require ((← tryFindProgramAddress buf 2 pid (buf+40) (buf+72)) == 0) 6014
  requireKeyEq (buf+40) (AccountView.keyPtr price) 6014
  requireKeyEq (a+10) (AccountView.keyPtr book) 6014
  SolanaM.require ((← loadU8 a 9) == (← loadU8 buf 72) && (← loadU64 a 50) > 0 &&
    (← loadU64 a 42) == (← loadU64 (AccountView.dataPtr book) 182)) 6014

end Program.LaneStartAccess
