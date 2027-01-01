import Create

/-! Test only. A narrow local caller for the maker's manage instruction.
The two banks run this identical fixture under the local clearing ID so
the controller is a runtime-derived signer. No registration or lane
logic is modeled here. It cannot serve as evidence for manage_maker_lane. -/
namespace ManageFixture
open LeanSVM Program Program.Owner

def entry (input : Ptr) : SolanaM Unit := do
  check ((← Input.numAccounts input) == 4)
  let (owner,ctrl,book,maker,ix,pid) ← Input.parse4 input
  requireSigner owner
  requireNonDup ctrl
  requireNonDup book
  requireNonDup maker
  requireWritable book
  let id := AccountView.keyPtr maker
  let a ← loadU64 id 0
  let b ← loadU64 id 8
  let c ← loadU64 id 16
  let d ← loadU64 id 24
  check ((a == 0x0ca896419b1190f3 && b == 0x107f87bf6b88b1bf &&
      c == 0x3107511c1894a784 && d == 0xf96761022de3f3b3) ||
    (a == 0xf529812e61496cf9 && b == 0xcd28f5f77dd8275d &&
      c == 0x2b10f1c9be5a65f3 && d == 0x35b8cd5503320b5b))
  requireKeyEq (AccountView.ownerPtr book) id
  check ((← AccountView.dataLen book) == 619)
  let record := AccountView.dataPtr book
  check ((← loadU64 record 0) == 0xde553e5b23792279)
  requireKeyEq (AccountView.keyPtr owner) (record+10)
  check (ix.len >= 8 && ix.len <= 512)
  check ((← loadU64 ix.ptr 0) == 0x2458964f36838da8)
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x74635f72656b616d
  storeU16 seeds 153 0x6c72
  seed seeds 0 (seeds+145) 10
  seed seeds 16 (record+106) 32
  let _ ← Create.find ctrl pid seeds 2
  let buf ← stackAlloc 256
  let metas := buf+40
  let infos := buf+88
  CPI.writeMeta metas owner 0 1
  CPI.writeMeta (metas+16) ctrl 0 1
  CPI.writeMeta (metas+32) book 1 0
  CPI.writeAccountInfo infos owner
  CPI.writeAccountInfo (infos+56) ctrl
  CPI.writeAccountInfo (infos+112) book
  CPI.writeInstruction buf id metas 3 ix.ptr ix.len
  let rc ← sysInvokeSignedC buf infos 3 (seeds+96) 1
  SolanaM.require (rc == 0) rc

end ManageFixture
