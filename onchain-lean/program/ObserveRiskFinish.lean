import ObserveRiskRoute
import CreateSettle

namespace Program.ObserveRiskFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveRisk ObserveRiskRoute CreateBank OwnerClock OwnerScratch

structure Readback (w : SvmState) (x : Slots) (e : Env) (d m st : Raw) : Prop where
  clock : ObserveRisk.Clock w e
  domain : Address.Stored w (AccountView.keyPtr x.d) d.account.key
  market : Address.Stored w (AccountView.keyPtr x.m) m.account.key
  terms : BytesAt w (AccountView.dataPtr x.m) m.data
  state : BytesAt w (AccountView.dataPtr x.st) st.data
  mAbove : w.stackSp.toNat ≤ (AccountView.dataPtr x.m).toNat
  sAbove : w.stackSp.toNat ≤ (AccountView.dataPtr x.st).toNat
  gAbove : w.stackSp.toNat ≤ (x.g+ABI.accLamportsOffset).toNat
  aAbove : w.stackSp.toNat ≤ (x.dst+ABI.accLamportsOffset).toNat
  payer : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.dst).toNat
  credit : (x.dst+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.dst).toNat
  dk : (AccountView.keyPtr x.d).toNat+32 ≤ (AccountView.dataPtr x.dst).toNat
  marketKey : (AccountView.keyPtr x.m).toNat+32 ≤ (AccountView.dataPtr x.dst).toNat
  mid : (AccountView.dataPtr x.m).toNat+83 ≤ (AccountView.dataPtr x.dst).toNat
  rev : (AccountView.dataPtr x.st).toNat+51 ≤ (AccountView.dataPtr x.dst).toNat

structure Saved (w post : SvmState) (x : Slots) (data : Bytes) : Prop where
  payer : funds post x.g = funds w x.g
  credit : funds post x.dst = funds w x.dst
  clock : GovernInput.Frame w (stamp w) 40
  writes : StoreImage.Updated (stamp w) post (AccountView.dataPtr x.dst) data

theorem finished {w : SvmState} {x : Slots} {e : Env} {d m st : Raw} (h : Readback w x e d m st)
    (ms : m.data.length = 83) (ss : st.data.length = 51)
    (zero : BytesAt w (AccountView.dataPtr x.dst) (Creation.zeros 243)) (cap : UInt16) (b : UInt8) :
    (∀ post, finish x cap b w = .ok () post → eligible e m st cap) ∧
    (eligible e m st cap → ∃ post, finish x cap b w = .ok () post ∧
      Saved w post x (record d m st cap b (deadline e))) := by
  have check := decision h.clock h.terms h.state ms ss cap
  constructor
  · intro post ok
    obtain ⟨k,t,guard,_⟩ := (bind_ok_iff ..).mp ok
    exact ((check k t).mp guard).1
  intro good
  have clk := (time h.clock).2
  have frame := GovernInput.below clk
  have bound := (AccountView.dataPtr x.dst).toNat_lt
  have left := h.mid
  have right := h.rev
  have a := h.aAbove
  have dest := h.credit
  have mp : (AccountView.dataPtr x.m+42).toNat = (AccountView.dataPtr x.m).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  have sp : (AccountView.dataPtr x.st+42).toNat = (AccountView.dataPtr x.st).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  obtain ⟨mid,lm⟩ := RegisterWrite.slice (keepInput h.terms h.mAbove frame) 42 4 (by omega) (by decide)
  obtain ⟨rev,ls⟩ := RegisterWrite.slice (keepInput h.state h.sAbove frame) 42 8 (by omega) (by decide)
  obtain ⟨post,last,out⟩ := ObserveRiskWrite.written (d := d) (m := m) (st := st)
    (mp := AccountView.dataPtr x.m) (sp := AccountView.dataPtr x.st)
    (keepInput zero (by omega) frame) (keepInput h.domain.bytes h.domain.above frame)
    (keepInput h.market.bytes h.market.above frame) mid lm rev ls (.inr h.dk) (.inr h.marketKey)
    (.inr (by omega)) (.inr (by omega)) cap b (UInt64.ofNat (deadline e))
  have small := good.2.2.2.2
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)] at out
  have debit := (CreateSettle.unchanged out _ h.payer).trans
    (CreateGrantClock.balance frame h.gAbove (Nat.le_trans h.payer (Nat.le_of_lt bound)))
  have credit := (CreateSettle.unchanged out _ h.credit).trans
    (CreateGrantClock.balance frame h.aAbove (by omega))
  exact ⟨post,(bind_ok_iff ..).mpr ⟨_,_,(check _ _).mpr ⟨good,rfl,rfl⟩,last⟩,debit,credit,clk,out⟩

end Program.ObserveRiskFinish
