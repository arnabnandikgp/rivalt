import FlatDefaultAddress

namespace Program.FlatDefaultParents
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
open Governance (field)
open AdlPermitRule (address)
open FlatDefaultAddress
open FlatDefaultData (Data Width)
open GovernCheck (Spec combine)
def run (q : Slots) : SolanaM Unit := do
  TopUpInsuranceAddress.base q.ins
  stateCheck q
  snapshotCheck q
  AdlPermitAddress.margin q.adl
  AdlPermitAddress.isolated q.adl
  AdlPermitAddress.layout q.adl
  AdlPermitAddress.execution q.adl

structure Responses (i0 : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  base : TopUpInsuranceAddress.BaseService i0 q.ins rt b.ins
  state : ∀ i1,
    TopUpInsuranceAddress.base q.ins i0 = .ok () i1 →
    AdlPermitSeeds.stateLookup i1 q.adl = rt.env.derive [Creation.seed "mstate",mid b,[byte b.st.raw 9]]
  snapshot : ∀ i1 i2,
    TopUpInsuranceAddress.base q.ins i0 = .ok () i1 →
    stateCheck q i1 = .ok () i2 →
    AdlPermitSeeds.snapshotLookup i2 q.adl = rt.env.derive [Creation.seed "risk_snap",field b.d.raw 10 2,mid b,[byte b.risk.raw 9]]
  margin : ∀ i1 i2 i3,
    TopUpInsuranceAddress.base q.ins i0 = .ok () i1 →
    stateCheck q i1 = .ok () i2 →
    snapshotCheck q i2 = .ok () i3 →
    AdlPermitSeeds.marginLookup i3 q.adl = rt.env.derive (StartRule.marginSeeds b.ma.raw)
  isolated : ∀ i1 i2 i3 i4,
    TopUpInsuranceAddress.base q.ins i0 = .ok () i1 →
    stateCheck q i1 = .ok () i2 →
    snapshotCheck q i2 = .ok () i3 →
    AdlPermitAddress.margin q.adl i3 = .ok () i4 →
    AdlPermitSeeds.isolatedLookup i4 q.adl = rt.env.derive [Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2,[byte b.ip.raw 9]]
  layout : ∀ i1 i2 i3 i4 i5,
    TopUpInsuranceAddress.base q.ins i0 = .ok () i1 →
    stateCheck q i1 = .ok () i2 →
    snapshotCheck q i2 = .ok () i3 →
    AdlPermitAddress.margin q.adl i3 = .ok () i4 →
    AdlPermitAddress.isolated q.adl i4 = .ok () i5 →
    AdlPermitSeeds.layoutLookup i5 q.adl = rt.env.derive [Creation.seed "risk_layout",mid b,[byte b.layout.raw 9]]
  execution : ∀ i1 i2 i3 i4 i5 i6,
    TopUpInsuranceAddress.base q.ins i0 = .ok () i1 →
    stateCheck q i1 = .ok () i2 →
    snapshotCheck q i2 = .ok () i3 →
    AdlPermitAddress.margin q.adl i3 = .ok () i4 →
    AdlPermitAddress.isolated q.adl i4 = .ok () i5 →
    AdlPermitAddress.layout q.adl i5 = .ok () i6 →
    AdlPermitSeeds.executionLookup i6 q.adl = rt.env.derive [Creation.seed "exec",address b.ip,[byte b.r.raw 9]]

theorem checked (h0 : Data s q msg b) (hd : header rt b)
    (service : Responses s q rt b) (room : 784 ≤ s.stackSp.toNat) :
    Spec s (run q s) 784 (parents rt b) := by
  have w := FlatDefaultData.width hd
  refine GovernCheck.change (P:=
    TopUpInsuranceRule.parents rt b.ins ∧ state rt b ∧ snapshot rt b ∧
    (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧ AdlPermitFields.marginRel b.adl) ∧
    (AdlPermitRule.pda rt b.ip [Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ∧
      AdlPermitFields.isolatedRel b.adl) ∧ AdlPermitRule.index rt b.adl) ?_ ?_
  case refine_2 =>
    simp only [parents,position,AdlPermitFields.marginRel,AdlPermitFields.isolatedRel,and_assoc]
    rfl
  unfold run
  have c0 := TopUpInsuranceAddress.checked h0.ins hd.1 service.base (by omega)
  refine combine (b:=608) c0 ?_
  intro i1 op1 fr1
  have level1 := fr1.level
  have h1 := h0.later fr1
  have c1 := stateSpec h1 w (by omega)
  rw [service.state i1 op1] at c1
  refine combine (b:=520) c1 ?_
  intro i2 op2 fr2
  have level2 := fr2.level
  have h2 := h1.later fr2
  have c2 := snapshotSpec h2 w (by omega)
  rw [service.snapshot i1 i2 op1 op2] at c2
  refine combine (b:=408) c2 ?_
  intro i3 op3 fr3
  have level3 := fr3.level
  have h3 := h2.later fr3
  have c3 := AdlPermitAddress.marginSpec h3.adl w.adl (by omega)
  rw [service.margin i1 i2 i3 op1 op2 op3] at c3
  refine combine (b:=304) c3 ?_
  intro i4 op4 fr4
  have level4 := fr4.level
  have h4 := h3.later fr4
  have c4 := AdlPermitAddress.isolatedSpec h4.adl w.adl (by omega)
  rw [service.isolated i1 i2 i3 i4 op1 op2 op3 op4] at c4
  refine combine (b:=184) c4 ?_
  intro i5 op5 fr5
  have level5 := fr5.level
  have h5 := h4.later fr5
  have c5 := AdlPermitAddress.layoutSpec h5.adl w.adl (by omega)
  rw [service.layout i1 i2 i3 i4 i5 op1 op2 op3 op4 op5] at c5
  refine combine (b:=88) c5 ?_
  intro i6 op6 fr6
  have level6 := fr6.level
  have h6 := h5.later fr6
  have c6 := AdlPermitAddress.executionSpec h6.adl w.adl (by omega)
  rw [service.execution i1 i2 i3 i4 i5 i6 op1 op2 op3 op4 op5 op6] at c6
  exact c6

end Program.FlatDefaultParents
