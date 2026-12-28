import CashVaultSigner

namespace Program.CashPay
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage EventBuffer CashSigner

/-! A withdrawal uses the vault as its source and a single group of
four signer slices. The first state is the state after portfolio work. -/
abbrev beginAt (s : SvmState) (p : Slots) := stage s (AccountView.dataPtr p.d)

def terms (y : Rows) (n : Ptr) := CashEntry.request (context y) n true

structure Space (s : SvmState) (p : Slots) : Prop where
  room : 680 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  aligned : s.stackSp.toNat % 8 = 0
  live : ∀ a ∈ views (CashSigner.signed p), AccWindow a

structure Keys (s : SvmState) (p : Slots) (y : Rows) : Prop where
  domain : Image s p.d y.d
  size : y.d.data.length = 82
  program : Address.Stored s (AccountView.keyPtr p.tok) y.tok.account.key
  src : Address.Stored s (AccountView.keyPtr p.v) y.v.account.key
  mint : Address.Stored s (AccountView.keyPtr p.mint) y.mint.account.key
  dst : Address.Stored s (AccountView.keyPtr p.w) y.w.account.key
  auth : Address.Stored s (AccountView.keyPtr p.auth) y.auth.account.key

structure Sent (s u : SvmState) (p : Slots) (y : Rows) (n b : Ptr) : Prop where
  op : transfer p n true s = invoke b (group s) 1 u
  staged : Staged (beginAt s p) u (CashSigner.signed p) n (group s) 1 b
  packet : Packet (beginAt s p) u (CashSigner.signed p) n (group s) 1 b
  signed : CashVaultSigner.Signer u (group s) y.d
  matchCall : ∀ z : SvmState, CashCall.Matches
    (cpiCallOf u.mem z.mem ((layout (CashSigner.signed p) b (group s) 1).call.inv u)) (terms y n)

variable {s t u : SvmState} {p : Slots} {y : Rows} {r : Runtime}

theorem keys (im : Images s p r y) {k : Nat} (fr : Frame s t k) : Keys t p y :=
  ⟨after im.d fr,im.ds,keyAfter im.token.address fr,keyAfter im.v.info.address fr,
    keyAfter im.mint.info.address fr,keyAfter im.w.info.address fr,keyAfter im.authority.address fr⟩

theorem send (space : Space s p) (input : Keys s p y) (n : Ptr) :
    ∃ b u, Sent s u p y n b := by
  have room := space.room
  have high := space.below
  have fr : Frame s (beginAt s p) 96 := CashSigner.frame (by omega) _
  have level := fr.level
  obtain ⟨b,u,step,packet,built⟩ := CashPacket.prepare (s := beginAt s p) (a := CashSigner.signed p)
    n (group s) 1 (by omega) (by omega) space.live
  have addr : CashCall.Addresses (beginAt s p) (CashSigner.signed p) (terms y n) :=
    ⟨keyAfter input.program fr,keyAfter input.src fr,keyAfter input.mint fr,
      keyAfter input.dst fr,keyAfter input.auth fr,rfl⟩
  refine ⟨b,u,(CashSigner.pay s p n).trans step,built,packet,?_,CashCall.decoded packet addr rfl⟩
  exact CashVaultSigner.table (by omega) input.domain.above input.domain.bytes input.size packet.record.above

end Program.CashPay
