import DefaultPendingAddress

namespace Program.DefaultPendingParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitSeeds DefaultPendingFields
open AdlPermitFields (marginRel isolatedRel layoutRel executionRel)
open GovernLookup (domainResult marketResult)
open GovernCheck (Spec combine asSpec)

def run (q : Slots) :=
  DefaultPendingAccounts.parents q.d q.m q.st q.risk q.ma q.ip q.l q.r q.pid

/-- Agreement on each address query reached in order. An absent address
is equally admissible as a service response. -/
structure Responses (i0 : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  domainKey : domainResult i0 q.d q.pid =
      rt.env.derive ([Creation.seed "domain",did b] ++ [[byte b.d.raw 9]])
  marketKey : ∀ i1,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    marketResult i1 q.m q.pid =
      rt.env.derive ([Creation.seed "market",mid b] ++ [[byte b.m.raw 9]])
  stateKey : ∀ i1 i2,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    stateLookup i2 (ptrs q) =
      rt.env.derive ([Creation.seed "mstate",mid b] ++ [[byte b.st.raw 9]])
  snapshotKey : ∀ i1 i2 i3,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    DefaultPendingAddress.state q i2 = .ok () i3 →
    snapshotLookup i3 (ptrs q) =
      rt.env.derive ([Creation.seed "risk_snap",did b,mid b] ++ [[byte b.risk.raw 9]])
  marginKey : ∀ i1 i2 i3 i4,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    DefaultPendingAddress.state q i2 = .ok () i3 →
    DefaultPendingAddress.snapshot q i3 = .ok () i4 →
    marginLookup i4 (ptrs q) =
      rt.env.derive (StartRule.marginSeeds b.ma.raw)
  isolatedKey : ∀ i1 i2 i3 i4 i5,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    DefaultPendingAddress.state q i2 = .ok () i3 →
    DefaultPendingAddress.snapshot q i3 = .ok () i4 →
    AdlPermitAddress.margin (ptrs q) i4 = .ok () i5 →
    isolatedLookup i5 (ptrs q) =
      rt.env.derive ([Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ++ [[byte b.ip.raw 9]])
  layoutKey : ∀ i1 i2 i3 i4 i5 i6,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    DefaultPendingAddress.state q i2 = .ok () i3 →
    DefaultPendingAddress.snapshot q i3 = .ok () i4 →
    AdlPermitAddress.margin (ptrs q) i4 = .ok () i5 →
    AdlPermitAddress.isolated (ptrs q) i5 = .ok () i6 →
    layoutLookup i6 (ptrs q) =
      rt.env.derive ([Creation.seed "risk_layout",mid b] ++ [[byte b.l.raw 9]])
  executionKey : ∀ i1 i2 i3 i4 i5 i6 i7,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    DefaultPendingAddress.state q i2 = .ok () i3 →
    DefaultPendingAddress.snapshot q i3 = .ok () i4 →
    AdlPermitAddress.margin (ptrs q) i4 = .ok () i5 →
    AdlPermitAddress.isolated (ptrs q) i5 = .ok () i6 →
    AdlPermitAddress.layout (ptrs q) i6 = .ok () i7 →
    executionLookup i7 (ptrs q) =
      rt.env.derive ([Creation.seed "exec",address b.ip] ++ [[byte b.r.raw 9]])

theorem checked (h0 : Data s q b) (w : Width b)
    (service : Responses s q rt b) (room : 784 ≤ s.stackSp.toNat) :
    Spec s (run q s) 784 (parents rt b) := by
  refine GovernCheck.change (P:=
    (pda rt b.d [Creation.seed "domain",did b] ∧ current b.d) ∧
    (pda rt b.m [Creation.seed "market",mid b] ∧ JournalOpenRule.tied b.m b.d) ∧
    (pda rt b.st [Creation.seed "mstate",mid b] ∧ stateRel b) ∧
    (pda rt b.risk [Creation.seed "risk_snap",did b,mid b] ∧ snapshotRel b) ∧
    (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧ marginRel (raw b)) ∧
    (pda rt b.ip [Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ∧ isolatedRel (raw b)) ∧
    (pda rt b.l [Creation.seed "risk_layout",mid b] ∧ layoutRel (raw b)) ∧
    (pda rt b.r [Creation.seed "exec",address b.ip] ∧ executionRel (raw b))) ?_ ?_
  case refine_2 =>
    simp only [parents,listing,snapshot,source,index,executionRel,and_assoc]
    rfl
  unfold run DefaultPendingAccounts.parents
  have check0 := JournalOpenAddress.domainSpec (pid:=q.pid) h0.d w.d (by omega)
  rw [service.domainKey] at check0
  refine combine (b:=696) check0 ?_
  intro i1 op1 fr1
  have level1 := fr1.level
  have h1 := h0.later fr1
  have check1 := JournalOpenAddress.marketSpec (pid:=q.pid) (b:=b.d) h1.d.key h1.m w.m (by omega)
  rw [service.marketKey i1 op1] at check1
  refine combine (b:=608) check1 ?_
  intro i2 op2 fr2
  have level2 := fr2.level
  have h2 := h1.later fr2
  have check2 := DefaultPendingAddress.stateSpec h2 w (by omega)
  rw [service.stateKey i1 i2 op1 op2] at check2
  refine combine (b:=520) check2 ?_
  intro i3 op3 fr3
  have level3 := fr3.level
  have h3 := h2.later fr3
  have check3 := DefaultPendingAddress.snapshotSpec h3 w (by omega)
  rw [service.snapshotKey i1 i2 i3 op1 op2 op3] at check3
  refine combine (b:=408) check3 ?_
  intro i4 op4 fr4
  have level4 := fr4.level
  have h4 := h3.later fr4
  have check4 := AdlPermitAddress.marginSpec h4.common w.common (by omega)
  rw [service.marginKey i1 i2 i3 i4 op1 op2 op3 op4] at check4
  refine combine (b:=304) check4 ?_
  intro i5 op5 fr5
  have level5 := fr5.level
  have h5 := h4.later fr5
  have check5 := AdlPermitAddress.isolatedSpec h5.common w.common (by omega)
  rw [service.isolatedKey i1 i2 i3 i4 i5 op1 op2 op3 op4 op5] at check5
  refine combine (b:=184) check5 ?_
  intro i6 op6 fr6
  have level6 := fr6.level
  have h6 := h5.later fr6
  have check6 := AdlPermitAddress.layoutSpec h6.common w.common (by omega)
  rw [service.layoutKey i1 i2 i3 i4 i5 i6 op1 op2 op3 op4 op5 op6] at check6
  refine combine (b:=88) check6 ?_
  intro i7 op7 fr7
  have level7 := fr7.level
  have h7 := h6.later fr7
  have check7 := AdlPermitAddress.executionSpec h7.common w.common (by omega)
  rw [service.executionKey i1 i2 i3 i4 i5 i6 i7 op1 op2 op3 op4 op5 op6 op7] at check7
  exact check7

end Program.DefaultPendingParents
