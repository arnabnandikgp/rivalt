import CashEffects

namespace Program.CashStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto

def deposit (p : Slots) : Views := ⟨p.tok,p.w,p.mint,p.v,p.o⟩

def terms (y : Rows) (n : Ptr) : Call := CashEntry.request (context y) n false

structure Space (s : SvmState) (p : Slots) : Prop where
  room : 1008 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  aligned : s.stackSp.toNat % 8 = 0
  live : ∀ a ∈ views (deposit p), AccWindow a

variable {s t u post : SvmState} {p : Slots} {y : Rows} {r : Runtime} {n b : Ptr}

theorem addresses (im : Images s p r y) (fr : Frame s t 424) (n : Ptr) :
    CashCall.Addresses t (deposit p) (terms y n) :=
  ⟨keyAfter im.token.address fr,keyAfter im.w.info.address fr,keyAfter im.mint.info.address fr,
    keyAfter im.v.info.address fr,keyAfter im.owner.address fr,rfl⟩

theorem issue (fr : Frame s t 424) (space : Space s p) (n : Ptr) :
    ∃ b u, transfer p n false t = invoke b 0 0 u ∧
      Packet t u (deposit p) n 0 0 b ∧ Staged t u (deposit p) n 0 0 b := by
  have level := fr.level
  obtain ⟨room,hi,_,live⟩ := space
  exact CashPacket.prepare (s := t) (a := deposit p) n 0 0 (by omega) (by omega) live

end Program.CashStage
