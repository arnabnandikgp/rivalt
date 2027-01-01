import ReceiptMaterialData
import ReceiptFinalPrepare
import ReceiptFinalFields

namespace Program.ReceiptMaterialHistory
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open GovernInput (Frame)
open GovernCheck (Spec combine asSpec)

open ReceiptFinalAddress (receiptSpec progressSpec linkTest)
open ReceiptFinalSeeds (receiptLookup progressLookup)
open ReceiptFinalFields (Field)
open SweepFeesEligible (load readByte requireStep)
open FlatDefaultEligibility (readHalf)
open AdlPermitRule (address)

def proof (q : Slots) : SolanaM Unit := do
  SweepFees.ledger q.d q.l q.pid
  ReceiptFinalAccounts.receipt q.r q.pid
  ReceiptFinalAccounts.progress q.r q.g q.pid
  ReceiptFinalAccounts.link q.d q.m q.r q.g
  ReceiptMaterialAccounts.history (dataPtr q.ma) (dataPtr q.ex) (dataPtr q.r)

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  ledger : CashLedgerGate.answer s q.l q.d q.pid =
    rt.env.derive (SweepFeesRule.cashSeeds b.cash.cash.cash)
  receipt : ∀ u, SweepFees.ledger q.d q.l q.pid s = .ok () u →
    receiptLookup u q.cash = rt.env.derive (ReceiptFinalHistorical.seeds b.r ++ [[byte b.r.raw 9]])
  progress : ∀ u v, SweepFees.ledger q.d q.l q.pid s = .ok () u →
    ReceiptFinalAccounts.receipt q.r q.pid u = .ok () v →
    progressLookup v q.cash = rt.env.derive [Creation.seed "receipt_settle",address b.r,[byte b.g.raw 9]]

theorem eqBoth {α : Type} {a b c d : α} (x : a = b) (y : c = d) :
    (a = c) = (b = d) := by rw [x,y]

theorem origin (im : Data s q msg b) (w : Width b) :
    ReceiptMaterialAccounts.history (dataPtr q.ma) (dataPtr q.ex) (dataPtr q.r) s = .ok () t ↔
      frozen b ∧ t = s := by
  have hm : Field s (dataPtr q.ma) b.ma 162 := ⟨im.ma.bytes,w.ma⟩
  have he : Field s (dataPtr q.ex) b.ex 124 := ⟨im.ex.bytes,w.ex⟩
  have hr : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have ma : s.mem (dataPtr q.ma+79) = byte b.ma.raw 79 := hm.one 79
  have cur : s.mem (dataPtr q.ex+81) = byte b.ex.raw 81 := he.one 81
  have shard : (s.readU16 (dataPtr q.ex+79) = s.readU16 (dataPtr q.r+78)) ↔
      Wire.read b.ex.raw.data 79 2 = Wire.read b.r.raw.data 78 2 := by
    rw [← UInt16.toNat_inj];exact iff_of_eq (eqBoth (he.two 79) (hr.two 78))
  have side : (s.mem (dataPtr q.ex+82) = s.mem (dataPtr q.r+80)) ↔
      byte b.ex.raw 82 = byte b.r.raw 80 := iff_of_eq (eqBoth (he.one 82) (hr.one 80))
  have off : (s.mem (dataPtr q.ex+91) = s.mem (dataPtr q.r+89)) ↔
      byte b.ex.raw 91 = byte b.r.raw 89 := iff_of_eq (eqBoth (he.one 91) (hr.one 89))
  have v83 : (s.readU64 (dataPtr q.ex+83) = s.readU64 (dataPtr q.r+81)) ↔
      ReceiptFinalHistorical.atoms b.ex 83 = ReceiptFinalHistorical.atoms b.r 81 := by
    rw [← UInt64.toNat_inj];exact iff_of_eq (eqBoth (he.eight 83) (hr.eight 81))
  have v92 : (s.readU64 (dataPtr q.ex+92) = s.readU64 (dataPtr q.r+90)) ↔
      ReceiptFinalHistorical.atoms b.ex 92 = ReceiptFinalHistorical.atoms b.r 90 := by
    rw [← UInt64.toNat_inj];exact iff_of_eq (eqBoth (he.eight 92) (hr.eight 90))
  have v100 : (s.readU64 (dataPtr q.ex+100) = s.readU64 (dataPtr q.r+98)) ↔
      ReceiptFinalHistorical.atoms b.ex 100 = ReceiptFinalHistorical.atoms b.r 98 := by
    rw [← UInt64.toNat_inj];exact iff_of_eq (eqBoth (he.eight 100) (hr.eight 98))
  simp only [ReceiptMaterialAccounts.history,frozen,load,readByte,readHalf,requireStep,
    require_ok_iff,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    ma,cur,shard,side,off,v83,v92,v100,and_assoc]

theorem checked (im : Data s q msg b) (w : Width b)
    (svc : Service s q rt b) (room : 352 ≤ s.stackSp.toNat) :
    Spec s (proof q s) 352 (historical rt b) := by
  unfold proof historical
  refine combine (b:=248) (SweepFeesAddress.cashChecked (q:=q.cash.cash.cash) (b:=b.cash.cash.cash)
    im.l im.d.key w.l (by omega) svc.ledger) ?_
  intro u a fr
  have l1 := fr.level
  have two := receiptSpec (im.later fr).cash w.cash (by omega)
  rw [svc.receipt u a] at two
  refine combine (b:=96) two ?_
  intro v c fv
  have l2 := fv.level
  have three := progressSpec ((im.later fr).later fv).cash w.cash (by omega)
  rw [svc.progress u v a c] at three
  refine combine (b:=0) three ?_
  intro z _ fz
  have fi := ((im.later fr).later fv).later fz
  refine GovernCheck.before (fun _ => linkTest (d:=b.d) (m:=b.m) (r:=b.r) (g:=b.g)
    fi.d.key fi.m.bytes w.m fi.r.bytes w.r fi.g.bytes w.g) ?_
  exact asSpec (fun _ => origin fi w)

end Program.ReceiptMaterialHistory
