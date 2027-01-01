import ReceiptMaterialData
import ReceiptFinalPrepare

namespace Program.ReceiptMaterialParents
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

open AdlPermitSeeds (marginLookup isolatedLookup executionLookup)
open AdlPermitRule (address)
open Governance (field)
open AdlPermitAddress (margin isolated execution)
open JournalOpenAddress (domainSpec marketSpec)
open GovernLookup (domainResult marketResult)

def first (q : Slots) : SolanaM Unit := do
  ProducerEnroll.domain q.d q.pid
  JournalOpen.market q.d q.m q.pid

def target (q : Slots) : SolanaM Unit := do
  margin q.adl
  isolated q.adl
  execution q.adl

structure BaseService (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  dom : domainResult s q.d q.pid = rt.env.derive (JournalOpenRule.domain b.d.raw)
  mkt : ∀ t, ProducerEnroll.domain q.d q.pid s = .ok () t →
    marketResult t q.m q.pid = rt.env.derive (JournalOpenRule.market b.m.raw)

structure AccountService (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  margin : marginLookup s q.adl = rt.env.derive (StartRule.marginSeeds b.ma.raw)
  isolated : ∀ u, AdlPermitAddress.margin q.adl s = .ok () u →
    isolatedLookup u q.adl = rt.env.derive
      [Creation.seed "iso",address b.ma,field b.m.raw 42 4,field b.ip.raw 42 2,[byte b.ip.raw 9]]
  executed : ∀ u v, AdlPermitAddress.margin q.adl s = .ok () u →
    AdlPermitAddress.isolated q.adl u = .ok () v →
    executionLookup v q.adl = rt.env.derive [Creation.seed "exec",address b.ip,[byte b.ex.raw 9]]

theorem baseChecked (im : Data s q msg b) (w : Width b)
    (service : BaseService s q rt b) (room : 176 ≤ s.stackSp.toNat) :
    Spec s (first q s) 176 (base rt b) := by
  have one := domainSpec (pid:=q.pid) im.d w.d (by omega)
  rw [service.dom] at one
  unfold first base
  refine combine (b:=88) one ?_
  intro u step fr
  have := fr.level
  have two := marketSpec (b:=b.d) (pid:=q.pid) (im.later fr).d.key (im.later fr).m w.m (by omega)
  rw [service.mkt u step] at two
  exact two

theorem sourceChecked (im : Data s q msg b) (w : Width b)
    (service : AccountService s q rt b) (room : 312 ≤ s.stackSp.toNat) :
    Spec s (target q s) 312 (source rt b) := by
  have one := AdlPermitAddress.marginSpec im.adl w.adl (by omega)
  rw [service.margin] at one
  unfold target source
  refine combine (b:=208) one ?_
  intro u a fu
  have l1 := fu.level
  have two := AdlPermitAddress.isolatedSpec (im.later fu).adl w.adl (by omega)
  rw [service.isolated u a] at two
  refine combine (b:=88) two ?_
  intro v d fv
  have l2 := fv.level
  have three := AdlPermitAddress.executionSpec ((im.later fu).later fv).adl w.adl (by omega)
  rw [service.executed u v a d] at three
  exact three

end Program.ReceiptMaterialParents
