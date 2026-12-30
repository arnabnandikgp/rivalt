import MakerExit
import FirmPublish

namespace Program.LaneEndAccess
open LeanSVM Owner

@[noinline] def budget (acc lane pid : Ptr) : SolanaM Unit := do
  MakerExit.header acc pid 76 0x462906f4ce9d4e28
  let a := AccountView.dataPtr acc
  let buf ← stackAlloc 112
  storeU64 buf 64 0x657275736f707865
  storeU64 buf 72 0x7061635f
  seed buf 0 (buf+64) 12
  seed buf 16 (AccountView.dataPtr lane+42) 4
  seed buf 32 (buf+76) 2
  seed buf 48 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+80)) == 0) Err.invalidSeeds
  requireKeyEq (buf+80) (AccountView.keyPtr acc) Err.invalidSeeds
  SolanaM.require ((← loadU8 a 8) == 7) 6004

@[noinline] def registration (o a b pid : Ptr) : SolanaM Unit := do
  FirmPublish.header a pid 215 0x420dd5c7976ac4e7
  let r := AccountView.dataPtr a
  let buf ← stackAlloc 88
  storeU64 buf 48 0x72656b616d
  seed buf 0 (buf+48) 5
  seed buf 16 (r+10) 4
  seed buf 32 (r+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr a) Err.invalidSeeds
  requireKeyEq (r+78) (AccountView.keyPtr b) 2001
  requireKeyEq (r+46) (AccountView.keyPtr o) 2001
  SolanaM.require ((← loadU8 r 8) == 7 && (← loadU8 r 214) == 1) 6014

@[noinline] def lane (reg account pos pid : Ptr) : SolanaM Unit := do
  MakerExit.header account pid 191 0x70a4844a5eb5c000
  let a := AccountView.dataPtr account
  let buf ← stackAlloc 128
  storeU64 buf 80 0x61635f72656b616d
  storeU64 buf 88 0x70
  seed buf 0 (buf+80) 9
  seed buf 16 (AccountView.dataPtr reg+10) 4
  seed buf 32 (a+42) 4
  seed buf 48 (buf+89) 2
  seed buf 64 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 5 pid (buf+96)) == 0) Err.invalidSeeds
  requireKeyEq (buf+96) (AccountView.keyPtr account) Err.invalidSeeds
  requireKeyEq (a+10) (AccountView.keyPtr reg) 2001
  requireKeyEq (a+46) (AccountView.keyPtr pos) 2001
  let active ← loadU8 a 190
  SolanaM.require ((← loadU8 a 8) == 7 && (active == 1 || active == 2)) 6014

@[noinline] def position (m lane acc pid : Ptr) : SolanaM Unit := do
  MakerExit.header acc pid 157 0x3e53b672c047a967
  let a := AccountView.dataPtr acc
  let l := AccountView.dataPtr lane
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  seed buf 0 (buf+80) 3
  seed buf 16 (AccountView.keyPtr m) 32
  seed buf 32 (l+42) 4
  seed buf 48 (buf+83) 2
  seed buf 64 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 5 pid (buf+88)) == 0) Err.invalidSeeds
  requireKeyEq (buf+88) (AccountView.keyPtr acc) Err.invalidSeeds
  requireKeyEq (a+10) (AccountView.keyPtr m) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 44) == 0 &&
    (← loadU32 a 53) == (← loadU32 l 42)) 6014

def prepare (o b r m l p pid : Ptr) : SolanaM Unit := do
  requireSigner o
  requireNonDup m 2040
  requireNonDup p 2040
  requireNonDup l 2040
  check ((← AccountView.dataLen l) == 191)
  budget b l pid
  registration o r m pid
  MakerExit.margin o r m pid
  lane r l p pid
  position m l p pid

end Program.LaneEndAccess
