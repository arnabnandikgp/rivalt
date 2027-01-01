import PlacementCostDecision

namespace Program.PlacementCostWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementCostCash (Enough)
open PlacementCostDecision (Local Terms)
open PlaceShape (bit byteAt)
variable {s : SvmState} {p ix a cash prior : Ptr} {msg snap : Bytes}

def risk (msg snap : Bytes) :=
  PlacementCostBound.amount (Wire.read msg 68 8) (Wire.read snap 135 8)
    (Wire.read msg 11 8) (Wire.read snap 177 2) (bit msg 67 == 1)

abbrev Approved (msg snap : Bytes) (cash prior : Ptr) :=
  Terms (Wire.read msg 68 8) (Wire.read msg 11 8) (Wire.read msg 108 8)
    (bit msg 10) (bit snap 213) ∧
  Enough cash.toNat prior.toNat (risk msg snap) (Wire.read msg 84 8)

def total (msg snap : Bytes) (prior : Ptr) := prior.toNat + risk msg snap + Wire.read msg 84 8

/-- The snapshot checks have already established the high word, mark
and rates. The caller provides a flat leg in the signed market, no other
markets, and an amount remaining after removal of the previous hold. -/
theorem run (im : BytesAt s ix msg) (size : 152 ≤ msg.length)
    (snapshot : BytesAt s a snap) (width : snap.length = 243) (fit : WideMemory.Fits p)
    (mark : Wire.read snap 135 8 ≤ 1000000000000000)
    (rate : Wire.read snap 177 2 ≤ 10000) (cash prior : Ptr) :
    ∃ t, Local s t p ∧ PlacementCost.flat p ix a cash prior s =
      if Approved msg snap cash prior then .ok (UInt64.ofNat (total msg snap prior)) t
      else .err 6012 t := by
  have qty : (s.readU64 (ix+68)).toNat = Wire.read msg 68 8 := read64 im 68 (by omega)
  have lim : (s.readU64 (ix+11)).toNat = Wire.read msg 11 8 := read64 im 11 (by omega)
  have fee : (s.readU64 (ix+84)).toNat = Wire.read msg 84 8 := read64 im 84 (by omega)
  have gen : (s.readU64 (ix+108)).toNat = Wire.read msg 108 8 := read64 im 108 (by omega)
  have price : (s.readU64 (a+135)).toNat = Wire.read snap 135 8 := read64 snapshot 135 (by omega)
  have imr : (s.readU16 (a+177)).toUInt64.toNat = Wire.read snap 177 2 := by
    rw [UInt16.toNat_toUInt64]
    exact OwnerRead.read16 snapshot 177 (by omega)
  have reduce : s.mem (ix+10) = bit msg 10 := byteAt im 10 (by omega)
  have side : s.mem (ix+67) = bit msg 67 := byteAt im 67 (by omega)
  have state : s.mem (a+213) = bit snap 213 := byteAt snapshot 213 (by omega)
  obtain ⟨t,localStep,ok⟩ := PlacementCostDecision.decision s p (s.readU64 (ix+68))
    (s.readU64 (a+135)) (s.readU64 (ix+11)) (s.readU16 (a+177)).toUInt64 cash prior
    (s.readU64 (ix+84)) (s.readU64 (ix+108)) (s.mem (ix+10)) (s.mem (a+213))
    (s.mem (ix+67)) fit (by omega) (by omega)
  refine ⟨t,localStep,?_⟩
  rw [PlacementCostDecision.load,ok,qty,price,imr,fee,gen,lim,side,reduce,state]
  rfl

theorem accepted (im : BytesAt s ix msg) (size : 152 ≤ msg.length)
    (snapshot : BytesAt s a snap) (width : snap.length = 243) (fit : WideMemory.Fits p)
    (mark : Wire.read snap 135 8 ≤ 1000000000000000)
    (rate : Wire.read snap 177 2 ≤ 10000) (n : Ptr) :
    (∃ t, PlacementCost.flat p ix a cash prior s = .ok n t) ↔
      Approved msg snap cash prior ∧ n.toNat = total msg snap prior := by
  obtain ⟨t,_,op⟩ := run im size snapshot width fit mark rate cash prior
  by_cases ready : Approved msg snap cash prior
  · have bound : total msg snap prior < 2^64 :=
      Nat.lt_of_le_of_lt ready.2.2.2 cash.toNat_lt
    rw [ite_eq_left ready] at op
    rw [eq_true ready,true_and]
    simp only [op,SvmStep.ok.injEq]
    rw [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt bound,eq_comm]
    exact ⟨fun ⟨_,ok,_⟩ => ok,fun ok => ⟨t,ok,rfl⟩⟩
  · rw [ite_eq_right ready] at op
    simp [op,ready]

end Program.PlacementCostWire
