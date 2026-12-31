import PlacementCost
import Register

/-! Fixed account checks for the two local placement instructions.
The authenticated risk entry is decoded by TradeSnapshot at its normal
position in the instruction, after order and candidate checks. -/
namespace Program.PlacementHeaders
open LeanSVM Owner

@[noinline] def signing (domain d pid : Ptr) : SolanaM Unit := do
  Govern.record d pid 76 0x639d0f8ee9227462 6002
  let a := AccountView.dataPtr d
  let buf ← stackAlloc 88
  storeU32 buf 48 0x6e676973
  seed buf 0 (buf+48) 4
  seed buf 16 (AccountView.keyPtr domain) 32
  seed buf 32 (a+9) 1
  Govern.checkAddress d pid buf 3 (buf+56)
  requireKeyEq (a+10) (AccountView.keyPtr domain) 2001
  SolanaM.require ((← loadU16 a 74) == 7) 6002

@[noinline] def listing (domain market state pid : Ptr) : SolanaM Unit := do
  Create.marketRecord market pid
  let m := AccountView.dataPtr market
  requireKeyEq (m+10) (AccountView.keyPtr domain) 2001
  Govern.record state pid 51 0xc2a4605fd77b7d00 6007
  let a := AccountView.dataPtr state
  let buf ← stackAlloc 88
  storeU64 buf 48 0x65746174736d
  seed buf 0 (buf+48) 6
  seed buf 16 (m+42) 4
  seed buf 32 (a+9) 1
  Govern.checkAddress state pid buf 3 (buf+56)
  requireKeyEq (a+10) (AccountView.keyPtr market) 2001
  SolanaM.require ((← loadU8 a 50) == 2) 6007

@[noinline] def snapshot (domain market acc pid : Ptr) : SolanaM Unit := do
  FirmPublish.header acc pid 243 0x0daa795200b17e82
  let a := AccountView.dataPtr acc
  let m := AccountView.dataPtr market
  requireKeyEq (a+11) (AccountView.keyPtr domain) 2001
  requireKeyEq (a+43) (AccountView.keyPtr market) 2001
  SolanaM.require ((← loadU32 a 75) == (← loadU32 m 42)) 6007
  let buf ← stackAlloc 112
  storeU64 buf 64 0x616e735f6b736972
  storeU8 buf 72 112
  seed buf 0 (buf+64) 9
  seed buf 16 (AccountView.dataPtr domain+10) 2
  seed buf 32 (m+42) 4
  seed buf 48 (a+9) 1
  Govern.checkAddress acc pid buf 4 (buf+80)

@[noinline] def layout (domain market acc pid : Ptr) : SolanaM Unit := do
  Register.layout acc pid
  let a := AccountView.dataPtr acc
  requireKeyEq (a+10) (AccountView.keyPtr domain) 2001
  SolanaM.require ((← loadU32 a 42) == (← loadU32 (AccountView.dataPtr market) 42)) 6021

@[noinline] def financial (domain ma rec pid : Ptr) : SolanaM Unit := do
  FirmPublish.header ma pid 1698 0x30a1c450c38e1198
  requireWritable ma
  OrderStart.marginKey ma pid
  let m := AccountView.dataPtr ma
  requireKeyEq (m+10) (AccountView.keyPtr domain) 2001
  OrderStart.current m
  SolanaM.require ((← loadU16 m 80) == 0 && (← loadU8 m 78) <= 1) 6005
  Govern.record rec pid 124 0xa82d6fe0ceb6c985 6023
  requireWritable rec
  let r := AccountView.dataPtr rec
  let buf ← stackAlloc 88
  storeU32 buf 48 0x63657865
  seed buf 0 (buf+48) 4
  seed buf 16 (r+10) 32
  seed buf 32 (r+9) 1
  Govern.checkAddress rec pid buf 3 (buf+56)
  requireKeyEq (r+42) (AccountView.keyPtr domain) 2001
  SolanaM.require ((← loadU8 r 74) == (← loadU8 m 78)) 6023

end Program.PlacementHeaders
