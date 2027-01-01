import CohortCloseView

namespace Program.CohortCloseParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open CohortCloseView (ptrs rowsOf View)
open FlatDefaultPrepare (CashService cash)
open FlatDefaultAddress
open FlatDefaultSeeds
open FlatDefaultData (Data Width)
open FlatDefaultRule (reserves)
open GovernCheck (Spec combine asSpec)
open TopUpInsuranceAddress (fund base)
open AdlPermitRule (address)

set_option maxHeartbeats 500000 in
theorem cashChecked {q : FlatDefaultWire.Slots} {b : FlatDefaultRule.Bundle} (im : Data s q msg b) (hd : TopUpInsuranceRule.typed rt b.ins ∧ TopUpInsuranceRule.assets b.ins)
    (width : Width b) (service : CashService s q rt b) (room : 520 ≤ s.stackSp.toNat) :
    Spec s (cash q s) 520 (reserves rt b) := by
  unfold cash reserves
  refine combine (b:=232) (TopUpInsuranceAddress.reserveChecked im.ins hd.1
    service.source (by omega)) ?_
  intro u paid fr
  have a := fr.level
  have two := im.later fr
  refine combine (b:=128) (SweepFeesAddress.cashChecked (q:=q.cash) (b:=b.cash)
    two.l two.d.key width.l (by omega) (service.ledger u paid)) ?_
  intro v cash fv
  have c := fv.level
  have three := two.later fv
  refine combine (b:=0) (SweepFeesVault.checked (q:=q.cash) (b:=b.cash)
    three.d width.d three.x.key three.w.key (by omega) (service.vault u v paid cash)) ?_
  intro _ _ ff
  have check := TopUpInsuranceAddress.accountsChecked (three.later ff).ins hd.2
  exact asSpec check

def run (q : Slots) : SolanaM Unit := do
  base (ptrs q).ins
  cash (ptrs q)
  settlementCheck (ptrs q)
  journalCheck (ptrs q)

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  domain : TopUpInsuranceAddress.BaseService s (ptrs q).ins rt (rowsOf b).ins
  reserves : ∀ u, base (ptrs q).ins s = .ok () u → CashService u (ptrs q) rt (rowsOf b)
  settlement : ∀ u v, base (ptrs q).ins s = .ok () u → cash (ptrs q) u = .ok () v →
    settlementLookup v (ptrs q) =
    rt.env.derive [Creation.seed "settle",b.market,Creation.zeros 2,[byte b.pool.raw 9]]
  journal : ∀ u v w, base (ptrs q).ins s = .ok () u → cash (ptrs q) u = .ok () v →
    settlementCheck (ptrs q) v = .ok () w → journalLookup w (ptrs q) =
    rt.env.derive [Creation.seed "ins_journal",address b.d,b.market,Creation.zeros 2,[byte b.j.raw 9]]

theorem checked (im : View s q msg b) (hd : header rt b) (svc : Service s q rt b)
    (room : 928 ≤ s.stackSp.toNat) : Spec s (run q s) 928 (parents rt b) := by
  have wid := CohortCloseView.width hd
  unfold run parents
  refine combine (b:=752) (TopUpInsuranceAddress.checked im.data.ins hd.2.1 svc.domain (by omega)) ?_
  intro u op1 fr1
  have one := fr1.level
  have i1 := im.data.later fr1
  refine combine (b:=232) (cashChecked (b:=rowsOf b) i1 ⟨hd.2.1,hd.2.2.1⟩ wid (svc.reserves u op1) (by omega)) ?_
  intro v op2 fr2
  have two := fr2.level
  have i2 := i1.later fr2
  have step := settlementSpec i2 wid (by omega)
  rw [svc.settlement u v op1 op2] at step
  refine combine (b:=128) step ?_
  intro w op3 fr3
  have three := fr3.level
  have last := journalSpec (i2.later fr3) wid (by omega)
  rw [svc.journal u v w op1 op2 op3] at last
  exact last

end Program.CohortCloseParents
