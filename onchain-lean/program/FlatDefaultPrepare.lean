import FlatDefaultParents
import SweepFeesVault

namespace Program.FlatDefaultPrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultAddress
open FlatDefaultData (Data Width)
open FlatDefaultSeeds
open GovernCheck (Spec combine asSpec)
open TopUpInsuranceAddress (fund)
open AdlPermitRule (address)

def cash (q : Slots) : SolanaM Unit := do
  fund q.ins q.a
  SweepFees.ledger q.d q.l q.pid
  SweepFees.vault q.d q.mint q.x q.w q.pid
  TopUpInsurance.accounts q.ins.g q.ins.mint q.a q.ins.vault q.ins.source

def caseRows (q : Slots) : SolanaM Unit := do
  settlementCheck q
  journalCheck q
  evidenceCheck q

structure CashService (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  source : TopUpInsuranceAddress.FundService s q.ins q.a rt b.ins
  ledger : ∀ u, fund q.ins q.a s = .ok () u →
    CashLedgerGate.answer u q.l q.d q.pid = rt.env.derive (SweepFeesRule.cashSeeds b.cash)
  vault : ∀ u v, fund q.ins q.a s = .ok () u → SweepFees.ledger q.d q.l q.pid u = .ok () v →
    SweepFeesVault.Service v q.cash rt b.cash

set_option maxHeartbeats 500000 in
theorem cashChecked (im : Data s q msg b) (hd : header rt b)
    (service : CashService s q rt b) (room : 520 ≤ s.stackSp.toNat) :
    Spec s (cash q s) 520 (reserves rt b) := by
  have width := FlatDefaultData.width hd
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
  have check := TopUpInsuranceAddress.accountsChecked (three.later ff).ins hd.2.2.2.1
  exact asSpec check

structure CaseService (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle) : Prop where
  settlement : settlementLookup s q =
    rt.env.derive [Creation.seed "settle",mid b,Creation.zeros 2,[byte b.pool.raw 9]]
  journal : ∀ u, settlementCheck q s = .ok () u → journalLookup u q =
    rt.env.derive [Creation.seed "ins_journal",address b.d,mid b,Creation.zeros 2,[byte b.j.raw 9]]
  evidence : ∀ u v, settlementCheck q s = .ok () u → journalCheck q u = .ok () v →
    evidenceLookup v q = rt.env.derive [Creation.seed "default_case",address b.d,mid b,
      (msg.drop 8).take 8,[byte b.e.raw 9]]

theorem caseChecked (im : Data s q msg b) (w : Width b) (sel : selected msg)
    (service : CaseService s q rt msg b) (room : 360 ≤ s.stackSp.toNat) :
    Spec s (caseRows q s) 360 (settlement rt b ∧ journal rt b ∧ evidence rt msg b) := by
  unfold caseRows
  have one := settlementSpec im w (by omega)
  rw [service.settlement] at one
  refine combine (b:=256) one ?_
  intro u a fr
  have l1 := fr.level
  have two := journalSpec (im.later fr) w (by omega)
  rw [service.journal u a] at two
  refine combine (b:=128) two ?_
  intro v c fv
  have l2 := fv.level
  have three := evidenceSpec sel ((im.later fr).later fv) w (by omega)
  rw [service.evidence u v a c] at three
  exact three

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle) : Prop where
  start : FlatDefaultParents.Responses s q rt b
  reserves : ∀ u, FlatDefaultParents.run q s = .ok () u → CashService u q rt b
  evidence : ∀ u v, FlatDefaultParents.run q s = .ok () u → cash q u = .ok () v →
    CaseService v q rt msg b

theorem parts : FlatDefaultWire.init q = (do
    FlatDefaultHeader.read q
    FlatDefaultParents.run q
    cash q
    caseRows q : SolanaM Unit) := by
  simp only [FlatDefaultWire.init,FlatDefaultAccounts.prepare,FlatDefaultHeader.read,
    FlatDefaultInput.identify,FlatDefaultParents.run,cash,caseRows,GovernRole.assoc]
  rfl

theorem prepared (im : FlatDefaultInput.Images s q rt b) (data : Data s q msg b)
    (sel : selected msg) (service : header rt b → Service s q rt msg b)
    (room : 1664 ≤ s.stackSp.toNat) :
    Spec s (FlatDefaultWire.init q s) 1664 (header rt b ∧ linkedRows rt msg b) := by
  rw [parts]
  unfold linkedRows
  refine combine (a:=0) (b:=1664) (asSpec (fun _ => FlatDefaultHeader.checked im)) ?_
  intro t op _
  obtain ⟨hd,rfl⟩ := (FlatDefaultHeader.checked im).mp op
  have svc := service hd
  refine combine (b:=880) (FlatDefaultParents.checked data hd svc.start (by omega)) ?_
  intro u a fr
  have l1 := fr.level
  refine combine (b:=360) (cashChecked (data.later fr) hd (svc.reserves u a) (by omega)) ?_
  intro v c fv
  have l2 := fv.level
  exact caseChecked ((data.later fr).later fv) (FlatDefaultData.width hd) sel
    (svc.evidence u v a c) (by omega)

end Program.FlatDefaultPrepare
