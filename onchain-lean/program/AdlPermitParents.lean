import AdlPermitAddress

namespace Program.AdlPermitParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitSeeds AdlPermitFields
open GovernLookup (domainResult marketResult)
open GovernCheck (Spec combine asSpec)

def run (q : Slots) :=
  AdlPermitAccounts.parents q.g q.d q.m q.st q.role q.risk q.e q.ma q.ip q.l q.r q.pid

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
    stateLookup i2 q =
      rt.env.derive ([Creation.seed "mstate",mid b] ++ [[byte b.st.raw 9]])
  guardianKey : ∀ i1 i2 i3,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    AdlPermitAddress.state q i2 = .ok () i3 →
    guardianLookup i3 q =
      rt.env.derive ([Creation.seed "role",did b,mid b,[2],address b.g] ++ [[byte b.role.raw 9]])
  snapshotKey : ∀ i1 i2 i3 i4,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    AdlPermitAddress.state q i2 = .ok () i3 →
    AdlPermitAddress.guardian q i3 = .ok () i4 →
    snapshotLookup i4 q =
      rt.env.derive ([Creation.seed "risk_snap",did b,mid b] ++ [[byte b.risk.raw 9]])
  evidenceKey : ∀ i1 i2 i3 i4 i5,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    AdlPermitAddress.state q i2 = .ok () i3 →
    AdlPermitAddress.guardian q i3 = .ok () i4 →
    AdlPermitAddress.snapshot q i4 = .ok () i5 →
    evidenceLookup i5 q =
      rt.env.derive ([Creation.seed "default_case",address b.d,mid b,field b.risk.raw 222 8] ++ [[byte b.e.raw 9]])
  marginKey : ∀ i1 i2 i3 i4 i5 i6,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    AdlPermitAddress.state q i2 = .ok () i3 →
    AdlPermitAddress.guardian q i3 = .ok () i4 →
    AdlPermitAddress.snapshot q i4 = .ok () i5 →
    AdlPermitAddress.evidence q i5 = .ok () i6 →
    marginLookup i6 q =
      rt.env.derive (StartRule.marginSeeds b.ma.raw)
  isolatedKey : ∀ i1 i2 i3 i4 i5 i6 i7,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    AdlPermitAddress.state q i2 = .ok () i3 →
    AdlPermitAddress.guardian q i3 = .ok () i4 →
    AdlPermitAddress.snapshot q i4 = .ok () i5 →
    AdlPermitAddress.evidence q i5 = .ok () i6 →
    AdlPermitAddress.margin q i6 = .ok () i7 →
    isolatedLookup i7 q =
      rt.env.derive ([Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ++ [[byte b.ip.raw 9]])
  layoutKey : ∀ i1 i2 i3 i4 i5 i6 i7 i8 i9,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    AdlPermitAddress.state q i2 = .ok () i3 →
    AdlPermitAddress.guardian q i3 = .ok () i4 →
    AdlPermitAddress.snapshot q i4 = .ok () i5 →
    AdlPermitAddress.evidence q i5 = .ok () i6 →
    AdlPermitAddress.margin q i6 = .ok () i7 →
    AdlPermitAddress.isolated q i7 = .ok () i8 →
    requireKeyEq (dataPtr q.e+62) (keyPtr q.ip) 6034 i8 = .ok () i9 →
    layoutLookup i9 q =
      rt.env.derive ([Creation.seed "risk_layout",mid b] ++ [[byte b.l.raw 9]])
  executionKey : ∀ i1 i2 i3 i4 i5 i6 i7 i8 i9 i10,
    ProducerEnroll.domain q.d q.pid i0 = .ok () i1 →
    JournalOpen.market q.d q.m q.pid i1 = .ok () i2 →
    AdlPermitAddress.state q i2 = .ok () i3 →
    AdlPermitAddress.guardian q i3 = .ok () i4 →
    AdlPermitAddress.snapshot q i4 = .ok () i5 →
    AdlPermitAddress.evidence q i5 = .ok () i6 →
    AdlPermitAddress.margin q i6 = .ok () i7 →
    AdlPermitAddress.isolated q i7 = .ok () i8 →
    requireKeyEq (dataPtr q.e+62) (keyPtr q.ip) 6034 i8 = .ok () i9 →
    AdlPermitAddress.layout q i9 = .ok () i10 →
    executionLookup i10 q =
      rt.env.derive ([Creation.seed "exec",address b.ip] ++ [[byte b.r.raw 9]])

theorem checked (h0 : Data s q b) (w : Width b)
    (service : Responses s q rt b) (room : 1048 ≤ s.stackSp.toNat) :
    Spec s (run q s) 1048 (parents rt b) := by
  refine GovernCheck.change (P:=
    (pda rt b.d [Creation.seed "domain",did b] ∧ current b.d) ∧
    (pda rt b.m [Creation.seed "market",mid b] ∧ JournalOpenRule.tied b.m b.d) ∧
    (pda rt b.st [Creation.seed "mstate",mid b] ∧ stateRel b) ∧
    (pda rt b.role [Creation.seed "role",did b,mid b,[2],address b.g] ∧ guardianRel b) ∧
    (pda rt b.risk [Creation.seed "risk_snap",did b,mid b] ∧ snapshotRel b) ∧
    (pda rt b.e [Creation.seed "default_case",address b.d,mid b,field b.risk.raw 222 8] ∧ evidenceRel b) ∧
    (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧ marginRel b) ∧
    (pda rt b.ip [Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ∧ isolatedRel b) ∧
    linked b.e b.ip 62 ∧
    (pda rt b.l [Creation.seed "risk_layout",mid b] ∧ layoutRel b) ∧
    (pda rt b.r [Creation.seed "exec",address b.ip] ∧ executionRel b)) ?_ ?_
  case refine_2 => simp only [parents,listing,guardian,detected,source,index,and_assoc]
  unfold run AdlPermitAccounts.parents
  have check0 := JournalOpenAddress.domainSpec (pid:=q.pid) h0.d w.d (by omega)
  rw [service.domainKey] at check0
  refine combine (b:=960) check0 ?_
  intro i1 op1 fr1
  have level1 := fr1.level
  have h1 := h0.later fr1
  have check1 := JournalOpenAddress.marketSpec (pid:=q.pid) (b:=b.d) h1.d.key h1.m w.m (by omega)
  rw [service.marketKey i1 op1] at check1
  refine combine (b:=872) check1 ?_
  intro i2 op2 fr2
  have level2 := fr2.level
  have h2 := h1.later fr2
  have check2 := AdlPermitAddress.stateSpec h2 w (by omega)
  rw [service.stateKey i1 i2 op1 op2] at check2
  refine combine (b:=784) check2 ?_
  intro i3 op3 fr3
  have level3 := fr3.level
  have h3 := h2.later fr3
  have check3 := AdlPermitAddress.guardianSpec h3 w (by omega)
  rw [service.guardianKey i1 i2 i3 op1 op2 op3] at check3
  refine combine (b:=648) check3 ?_
  intro i4 op4 fr4
  have level4 := fr4.level
  have h4 := h3.later fr4
  have check4 := AdlPermitAddress.snapshotSpec h4 w (by omega)
  rw [service.snapshotKey i1 i2 i3 i4 op1 op2 op3 op4] at check4
  refine combine (b:=536) check4 ?_
  intro i5 op5 fr5
  have level5 := fr5.level
  have h5 := h4.later fr5
  have check5 := AdlPermitAddress.evidenceSpec h5 w (by omega)
  rw [service.evidenceKey i1 i2 i3 i4 i5 op1 op2 op3 op4 op5] at check5
  refine combine (b:=408) check5 ?_
  intro i6 op6 fr6
  have level6 := fr6.level
  have h6 := h5.later fr6
  have check6 := AdlPermitAddress.marginSpec h6 w (by omega)
  rw [service.marginKey i1 i2 i3 i4 i5 i6 op1 op2 op3 op4 op5 op6] at check6
  refine combine (b:=304) check6 ?_
  intro i7 op7 fr7
  have level7 := fr7.level
  have h7 := h6.later fr7
  have check7 := AdlPermitAddress.isolatedSpec h7 w (by omega)
  rw [service.isolatedKey i1 i2 i3 i4 i5 i6 i7 op1 op2 op3 op4 op5 op6 op7] at check7
  refine combine (b:=184) check7 ?_
  intro i8 op8 fr8
  have level8 := fr8.level
  have h8 := h7.later fr8
  have check8 := asSpec (f:=requireKeyEq (dataPtr q.e+62) (keyPtr q.ip) 6034) (fun _ => bound h8 w)
  refine combine (b:=184) check8 ?_
  intro i9 op9 fr9
  have level9 := fr9.level
  have h9 := h8.later fr9
  have check9 := AdlPermitAddress.layoutSpec h9 w (by omega)
  rw [service.layoutKey i1 i2 i3 i4 i5 i6 i7 i8 i9 op1 op2 op3 op4 op5 op6 op7 op8 op9] at check9
  refine combine (b:=88) check9 ?_
  intro i10 op10 fr10
  have level10 := fr10.level
  have h10 := h9.later fr10
  have check10 := AdlPermitAddress.executionSpec h10 w (by omega)
  rw [service.executionKey i1 i2 i3 i4 i5 i6 i7 i8 i9 i10 op1 op2 op3 op4 op5 op6 op7 op8 op9 op10] at check10
  exact check10

end Program.AdlPermitParents
