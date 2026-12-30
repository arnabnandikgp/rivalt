import CollectSerialized

namespace Program.CollectWalk
open LeanSVM LeanSVM.Verify Owner Collect

/-! Split the actual preparation code into snapshot selection,
row settlement and accumulation. The split follows the order of the
calls and does not assume that any of them succeeds. -/
def resolve (ctx slot : Ptr) : SolanaM Ptr := do
  let pid ← loadU64 ctx 0
  let d ← loadU64 ctx 8
  let buf ← stackAlloc 112
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 slot 4
  check ((← tryFindProgramAddress buf 2 pid (buf+64) (buf+96)) == 0)
  storeU64 buf 48 0x65746174736d
  let state ← lookup ctx buf 2
  Govern.record state pid 51 0xc2a4605fd77b7d00
  let s := AccountView.dataPtr state
  requireKeyEq (s+10) (buf+64) 6027
  storeU64 buf 48 0x616e735f6b736972
  storeU8 buf 56 112
  seed buf 0 (buf+48) 9
  seed buf 16 (AccountView.dataPtr d+10) 2
  seed buf 32 slot 4
  let risk ← lookup ctx buf 3
  Govern.record risk pid 243 0x0daa795200b17e82
  let a : UInt64 := AccountView.dataPtr risk
  requireKeyEq (a+11) (AccountView.keyPtr d) 6027
  requireKeyEq (a+43) (buf+64) 6027
  SolanaM.require ((← loadU32 a 75) == (← loadU32 slot 0)) 6027
  let profile ← loadU8 a 10
  SolanaM.require ((profile == 1 || profile == 2) && (← loadU64 a 230) > 0 &&
    (← loadU64 a 169) == (← loadU64 s 42)) 6018
  let pubSlot ← loadU64 a 119
  let pubTime ← loadU64 a 127
  let height ← loadU64 ctx 40
  let now ← loadU64 ctx 72
  SolanaM.require (pubSlot <= height && height - pubSlot <= 4000 && pubTime <= now &&
    now < 0x8000000000000000 && now - pubTime <= 600) 6018
  let next ← loadU64 a 205
  SolanaM.require (now < next && next < 0x8000000000000000) 6019
  let status ← loadU8 a 213
  SolanaM.require (status <= 2 && (← loadU64 a 214) > 0 &&
    (status == 0 || (← loadU64 a 222) > 0)) 6020
  return a

def accumulate (ctx slot row a size : Ptr) (short : Prop) [Decidable short] : SolanaM Unit := do
  Wide.add (ctx+80) (ctx+80) (row+48)
  let mark ← stackAlloc 32
  Wide.product mark size (← loadU64 a 135)
  Wide.times (mark+16) mark (← loadU16 a 177).toUInt64
  Wide.add (ctx+96) (ctx+96) (mark+16)
  Wide.times mark mark 1000000
  if short then Wide.negate mark mark
  Wide.sub mark mark (slot+12)
  Wide.add mark mark (row+16)
  Wide.add mark mark (row+32)
  if ← Wide.sign mark then Wide.sub (ctx+112) (ctx+112) mark

theorem snapshot (ctx slot : Ptr) :
    Collect.snapshot ctx slot = (do
      let a ← resolve ctx slot
      CollectRates.check a
      return a : SolanaM Ptr) := by
  simp only [Collect.snapshot,resolve,CollectRates.check,GovernRole.assoc,CreateInvoke.pureBind]

def after (ctx slot row a : Ptr) : SolanaM Unit := do
  let q ← loadU64 slot 4
  let short := q >= 0x8000000000000000
  let size := if short then 0-q else q
  Collect.position slot size short
  Collect.settle slot a row size short
  accumulate ctx slot row a size short

theorem first (ctx slot row : Ptr) :
    Collect.prepare ctx slot row =
      (Collect.snapshot ctx slot >>= fun a => after ctx slot row a) := by
  simp only [Collect.prepare,after,accumulate]

end Program.CollectWalk
