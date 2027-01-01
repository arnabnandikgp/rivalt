import CohortCloseAddress
import CohortCloseCapacity

namespace Program.CohortCloseReceiverKeys
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open CohortCloseAddress
open CohortCloseView (ptrs rowsOf View)
open AdlPermitRule (pda current linked address)
open Governance (field)
open GovernCheck (Spec combine)
def run (q : Slots) : SolanaM Unit := do
  CohortCloseAddress.state (ptrs q).adl
  snapshotCheck (ptrs q)
  CohortCloseAddress.layout (ptrs q).adl
  CohortCloseAddress.margin (ptrs q).adl
  CohortCloseAddress.isolated (ptrs q).adl
  CohortCloseAddress.execution (ptrs q).adl
  CohortCloseCapacity.check q

structure Service (i0 : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  state : AdlPermitSeeds.stateLookup i0 (ptrs q).adl =
      rt.env.derive [Creation.seed "mstate",b.market,[byte b.st.raw 9]]
  snapshot : ∀ i1,
    CohortCloseAddress.state (ptrs q).adl i0 = .ok () i1 →
    AdlPermitSeeds.snapshotLookup i1 (ptrs q).adl =
      rt.env.derive [Creation.seed "risk_snap",field b.d.raw 10 2,b.market,[byte b.risk.raw 9]]
  layout : ∀ i1 i2,
    CohortCloseAddress.state (ptrs q).adl i0 = .ok () i1 →
    snapshotCheck (ptrs q) i1 = .ok () i2 →
    AdlPermitSeeds.layoutLookup i2 (ptrs q).adl =
      rt.env.derive [Creation.seed "risk_layout",b.market,[byte b.ly.raw 9]]
  margin : ∀ i1 i2 i3,
    CohortCloseAddress.state (ptrs q).adl i0 = .ok () i1 →
    snapshotCheck (ptrs q) i1 = .ok () i2 →
    CohortCloseAddress.layout (ptrs q).adl i2 = .ok () i3 →
    AdlPermitSeeds.marginLookup i3 (ptrs q).adl =
      rt.env.derive (StartRule.marginSeeds b.ma.raw)
  isolated : ∀ i1 i2 i3 i4,
    CohortCloseAddress.state (ptrs q).adl i0 = .ok () i1 →
    snapshotCheck (ptrs q) i1 = .ok () i2 →
    CohortCloseAddress.layout (ptrs q).adl i2 = .ok () i3 →
    CohortCloseAddress.margin (ptrs q).adl i3 = .ok () i4 →
    AdlPermitSeeds.isolatedLookup i4 (ptrs q).adl =
      rt.env.derive [Creation.seed "iso",address b.ma,b.market,field b.ip.raw 42 2,[byte b.ip.raw 9]]
  execution : ∀ i1 i2 i3 i4 i5,
    CohortCloseAddress.state (ptrs q).adl i0 = .ok () i1 →
    snapshotCheck (ptrs q) i1 = .ok () i2 →
    CohortCloseAddress.layout (ptrs q).adl i2 = .ok () i3 →
    CohortCloseAddress.margin (ptrs q).adl i3 = .ok () i4 →
    CohortCloseAddress.isolated (ptrs q).adl i4 = .ok () i5 →
    AdlPermitSeeds.executionLookup i5 (ptrs q).adl =
      rt.env.derive [Creation.seed "exec",address b.ip,[byte b.ex.raw 9]]
  capacity : ∀ i1 i2 i3 i4 i5 i6,
    CohortCloseAddress.state (ptrs q).adl i0 = .ok () i1 →
    snapshotCheck (ptrs q) i1 = .ok () i2 →
    CohortCloseAddress.layout (ptrs q).adl i2 = .ok () i3 →
    CohortCloseAddress.margin (ptrs q).adl i3 = .ok () i4 →
    CohortCloseAddress.isolated (ptrs q).adl i4 = .ok () i5 →
    CohortCloseAddress.execution (ptrs q).adl i5 = .ok () i6 →
    CohortCloseCapacity.capacityLookup i6 q =
      rt.env.derive [Creation.seed "backstop_cap",address b.ma,b.market,[byte b.c.raw 9]]

/-- The record kind and market are checked after the proposed leg is computed. -/
abbrev Keyed (rt : Runtime) (b : Bundle) :=
  (pda rt b.st [Creation.seed "mstate",b.market] ∧ AdlPermitFields.stateRel (rowsOf b).adl) ∧
  FlatDefaultRule.snapshot rt b.cash ∧
  (pda rt b.ly [Creation.seed "risk_layout",b.market] ∧ AdlPermitFields.layoutRel (rowsOf b).adl) ∧
  (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧
    CohortCloseFields.marginRel (rowsOf b).adl) ∧
  (pda rt b.ip [Creation.seed "iso",address b.ma,b.market,field b.ip.raw 42 2] ∧
    AdlPermitFields.isolatedRel (rowsOf b).adl) ∧
  (pda rt b.ex [Creation.seed "exec",address b.ip] ∧ CohortCloseFields.executionRel (rowsOf b).adl) ∧
  pda rt b.c [Creation.seed "backstop_cap",address b.ma,b.market] ∧ CohortCloseCapacity.allowed b

abbrev Kind (b : Bundle) := byte b.ex.raw 74 = 0 ∧ field b.ex.raw 75 4 = b.market

theorem eligible : receiver rt b ↔ Keyed rt b ∧ Kind b := by
  have code : 2 ≤ byte b.st.raw 50 ∧ byte b.st.raw 50 ≤ 3 ↔
      byte b.st.raw 50 = 2 ∨ byte b.st.raw 50 = 3 := by
    simp only [UInt8.le_iff_toNat_le,← UInt8.toNat_inj,show (2:UInt8).toNat = 2 by rfl,
      show (3:UInt8).toNat = 3 by rfl]
    omega
  constructor
  · rintro ⟨⟨ka,la,va,lo⟩,hi,ss,⟨⟨km,lm,vm,a,c,u⟩,ip⟩,role,⟨ly,ke,le,li,ve,tagged⟩,cap⟩
    exact ⟨⟨⟨ka,la,va,code.mp ⟨lo,hi⟩⟩,ss,ly,⟨km,lm,vm,role,a,c,u⟩,ip,⟨ke,le,li,ve⟩,cap⟩,tagged⟩
  · rintro ⟨⟨⟨ka,la,va,codeOK⟩,ss,ly,⟨km,lm,vm,role,a,c,u⟩,ip,⟨ke,le,li,ve⟩,cap⟩,tagged⟩
    obtain ⟨lo,hi⟩ := code.mpr codeOK
    exact ⟨⟨ka,la,va,lo⟩,hi,ss,⟨⟨km,lm,vm,a,c,u⟩,ip⟩,role,⟨ly,ke,le,li,ve,tagged⟩,cap⟩

theorem checked (h0 : View s q msg b) (hd : header rt b)
    (svc : Service s q rt b) (room : 720 ≤ s.stackSp.toNat) :
    Spec s (run q s) 720 (Keyed rt b) := by
  have wid := CohortCloseView.width hd
  unfold run Keyed
  have s0 := stateSpec h0.data.adl wid.adl (by omega)
  rw [svc.state] at s0
  refine combine (b:=632) s0 ?_
  intro i1 op1 fr1
  have level1 := fr1.level
  have h1 := h0.later fr1
  have s1 := snapshotSpec h1.data wid (by omega)
  rw [svc.snapshot i1 op1] at s1
  refine combine (b:=520) s1 ?_
  intro i2 op2 fr2
  have level2 := fr2.level
  have h2 := h1.later fr2
  have s2 := layoutSpec h2.data.adl wid.adl (by omega)
  rw [svc.layout i1 i2 op1 op2] at s2
  refine combine (b:=424) s2 ?_
  intro i3 op3 fr3
  have level3 := fr3.level
  have h3 := h2.later fr3
  have s3 := marginSpec h3.data.adl wid.adl (by omega)
  rw [svc.margin i1 i2 i3 op1 op2 op3] at s3
  refine combine (b:=320) s3 ?_
  intro i4 op4 fr4
  have level4 := fr4.level
  have h4 := h3.later fr4
  have s4 := isolatedSpec h4.data.adl wid.adl (by omega)
  rw [svc.isolated i1 i2 i3 i4 op1 op2 op3 op4] at s4
  refine combine (b:=200) s4 ?_
  intro i5 op5 fr5
  have level5 := fr5.level
  have h5 := h4.later fr5
  have s5 := executionSpec h5.data.adl wid.adl (by omega)
  rw [svc.execution i1 i2 i3 i4 i5 op1 op2 op3 op4 op5] at s5
  refine combine (b:=112) s5 ?_
  intro i6 op6 fr6
  have level6 := fr6.level
  have h6 := h5.later fr6
  have s6 := CohortCloseCapacity.checked h6 hd (by omega)
  rw [svc.capacity i1 i2 i3 i4 i5 i6 op1 op2 op3 op4 op5 op6] at s6
  exact s6

end Program.CohortCloseReceiverKeys
