import ReceiptFinalAddress
import ReceiptFinalParents
import ReceiptFinalHeader
import FlatDefaultPrepare

namespace Program.ReceiptFinalPrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalData (Data Width)
open ReceiptFinalAddress
open ReceiptFinalSeeds
open ReceiptFinalParents
open FlatDefaultPrepare (CashService cash)
open FlatDefaultSeeds (settlementLookup journalLookup)
open TopUpInsuranceAddress (base)
open AdlPermitRule (address)
open GovernCheck (Spec combine asSpec)
set_option maxHeartbeats 500000 in
theorem cashChecked (im : Data s q msg b) (hd : header rt b)
    (service : CashService s q.cash rt b.cash) (room : 520 ≤ s.stackSp.toNat) :
    Spec s (cash q.cash s) 520 (FlatDefaultRule.reserves rt b.cash) := by
  have width := ReceiptFinalData.width hd
  unfold cash FlatDefaultRule.reserves
  refine combine (b:=232) (TopUpInsuranceAddress.reserveChecked im.cash.ins hd.1
    service.source (by omega)) ?_
  intro u paid fr
  have a := fr.level
  have two := im.later fr
  refine combine (b:=128) (SweepFeesAddress.cashChecked (q:=q.cash.cash) (b:=b.cash.cash)
    two.l two.d.key width.l (by omega) (service.ledger u paid)) ?_
  intro v cash fv
  have c := fv.level
  have three := two.later fv
  refine combine (b:=0) (SweepFeesVault.checked (q:=q.cash.cash) (b:=b.cash.cash)
    three.d width.d three.x.key three.w.key (by omega) (service.vault u v paid cash)) ?_
  intro _ _ ff
  have check := TopUpInsuranceAddress.accountsChecked (three.later ff).cash.ins hd.2.1
  exact asSpec check


abbrev r0 (q : Slots) := ReceiptFinalAccounts.receipt q.r q.pid
abbrev g0 (q : Slots) := ReceiptFinalAccounts.progress q.r q.g q.pid
def tailRows (q : Slots) : SolanaM Unit := do
  settlementCheck q
  journalCheck q
  r0 q
  g0 q
  ReceiptFinalAccounts.link q.d q.m q.r q.g

structure CaseService (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  settlement : settlementLookup s q.cash =
    rt.env.derive [Creation.seed "settle",FlatDefaultRule.mid b.cash,Creation.zeros 2,[byte b.pool.raw 9]]
  journal : ∀ u, settlementCheck q s = .ok () u → journalLookup u q.cash =
    rt.env.derive [Creation.seed "ins_journal",address b.d,FlatDefaultRule.mid b.cash,
      Creation.zeros 2,[byte b.j.raw 9]]
  receipt : ∀ u v, settlementCheck q s = .ok () u → journalCheck q u = .ok () v →
    receiptLookup v q = rt.env.derive (ReceiptFinalHistorical.seeds b.r ++ [[byte b.r.raw 9]])
  progress : ∀ u v w, settlementCheck q s = .ok () u → journalCheck q u = .ok () v →
    r0 q v = .ok () w → progressLookup w q =
    rt.env.derive [Creation.seed "receipt_settle",address b.r,[byte b.g.raw 9]]

theorem caseChecked (im : Data s q msg b) (w : Width b)
    (service : CaseService s q rt b) (room : 480 ≤ s.stackSp.toNat) :
    Spec s (tailRows q s) 480 (FlatDefaultRule.settlement rt b.cash ∧
      FlatDefaultRule.journal rt b.cash ∧ ReceiptFinalHistorical.receipt rt b.r ∧
      ReceiptFinalHistorical.progress rt b.r b.g ∧ ReceiptFinalHistorical.link b.d b.m b.r b.g) := by
  unfold tailRows
  have one := settlementSpec im w (by omega)
  rw [service.settlement] at one
  refine combine (b:=376) one ?_
  intro u a fr
  have l1 := fr.level
  have two := journalSpec (im.later fr) w (by omega)
  rw [service.journal u a] at two
  refine combine (b:=248) two ?_
  intro v c fv
  have l2 := fv.level
  have three := receiptSpec ((im.later fr).later fv) w (by omega)
  rw [service.receipt u v a c] at three
  refine combine (b:=96) three ?_
  intro z d fz
  have l3 := fz.level
  have four := progressSpec (((im.later fr).later fv).later fz) w (by omega)
  rw [service.progress u v z a c d] at four
  refine combine (b:=0) four ?_
  intro _ _ fg
  have fi := (((im.later fr).later fv).later fz).later fg
  exact asSpec fun _ => linkTest (d:=b.d) (m:=b.m) (r:=b.r) (g:=b.g)
    fi.d.key fi.m.bytes w.m fi.r.bytes w.r fi.g.bytes w.g

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  start : TopUpInsuranceAddress.BaseService s q.cash.ins rt b.cash.ins
  reserves : ∀ u, base q.cash.ins s = .ok () u → CashService u q.cash rt b.cash
  records : ∀ u v, base q.cash.ins s = .ok () u → cash q.cash u = .ok () v →
    CaseService v q rt b

theorem parts : ReceiptFinalWire.init q = (do
    ReceiptFinalHeader.read q
    base q.cash.ins
    cash q.cash
    tailRows q : SolanaM Unit) := by
  simp only [ReceiptFinalWire.init,ReceiptFinalAccounts.prepare,ReceiptFinalHeader.read,
    ReceiptFinalInput.identify,base,cash,tailRows,GovernRole.assoc]
  rfl

theorem prepared (im : ReceiptFinalInput.Images s q rt b) (data : Data s q msg b)
    (service : header rt b → Service s q rt b) (room : 1176 ≤ s.stackSp.toNat) :
    Spec s (ReceiptFinalWire.init q s) 1176 (header rt b ∧ linked rt b) := by
  rw [parts]
  unfold linked
  refine combine (a:=0) (b:=1176) (asSpec (fun _ => ReceiptFinalHeader.checked im)) ?_
  intro t op _
  obtain ⟨hd,rfl⟩ := (ReceiptFinalHeader.checked im).mp op
  have svc := service hd
  refine combine (b:=1000) (TopUpInsuranceAddress.checked data.cash.ins hd.1 svc.start (by omega)) ?_
  intro u a fr
  have l1 := fr.level
  refine combine (b:=480) (cashChecked (data.later fr) hd (svc.reserves u a) (by omega)) ?_
  intro v c fv
  have l2 := fv.level
  exact caseChecked ((data.later fr).later fv) (ReceiptFinalData.width hd)
    (svc.records u v a c) (by omega)

end Program.ReceiptFinalPrepare
