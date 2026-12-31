import PlacementWireStart

namespace Program.PlacementWireQuote
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Layout)
open PlacementExposure (Reads)
open Portfolio (Row validLeg)
open GovernInput (Frame)
open CollectSequence (bind refused)
variable {s t : SvmState} {p slot a ix cash prior : Ptr} {x : Row} {msg snap : Bytes}
open PlaceShape (bit byteAt)
open PlacementCharge (lots limit fee reduce)
open PlacementBudgetRead (output)

def amount (msg snap : Bytes) (cash prior : Ptr) (x : Row) : Option Int :=
  PlacementPreview.reserve cash.toNat 0 prior.toNat [] [] x (lots msg) (limit msg)
    (fee msg) (Wire.read msg 108 8) (bit snap 213 != 0) (reduce msg)

theorem run (data : Reads s p slot a x) (room : 48 ≤ s.stackSp.toNat)
    (above : s.stackSp.toNat ≤ p.toNat) (ok : PlacementPreview.sound x = true)
    (im : BytesAt s ix msg) (size : 152 ≤ msg.length)
    (snapshot : BytesAt s a snap) (width : snap.length = 243) (cash prior : Ptr) :
    ∃ t, PlacementDraftCheck.Effort s t p ∧ PlacementWireStart.read p slot a ix cash prior s =
      output t (amount msg snap cash prior x) := by
  have h : Space p := by
    have := data.area.riskLo
    have := data.area.riskHi
    unfold Space;omega
  have qty : (s.readU64 (ix+68)).toNat = Wire.read msg 68 8 := read64 im 68 (by omega)
  have lim : (s.readU64 (ix+11)).toNat = Wire.read msg 11 8 := read64 im 11 (by omega)
  have fees : (s.readU64 (ix+84)).toNat = Wire.read msg 84 8 := read64 im 84 (by omega)
  have gen : (s.readU64 (ix+108)).toNat = Wire.read msg 108 8 := read64 im 108 (by omega)
  have red : s.mem (ix+10) = bit msg 10 := byteAt im 10 (by omega)
  have side : s.mem (ix+67) = bit msg 67 := byteAt im 67 (by omega)
  have state : s.mem (a+213) = bit snap 213 := byteAt snapshot 213 (by omega)
  obtain ⟨t,fr,done⟩ := PlacementPricing.single h data room above ok cash 0 prior
    (s.readU64 (ix+84)) (s.readU64 (ix+68)) (s.readU64 (ix+11)) (s.readU64 (ix+108))
    (s.mem (ix+67) == 1) (s.mem (a+213) != 0) (s.mem (ix+10) == 1)
  refine ⟨t,fr,?_⟩
  unfold PlacementPricing.expected at done
  rw [red,side,state] at done
  simp only [qty,lim,fees,gen,UInt64.toNat_zero,Int.natCast_zero] at done
  simp only [PlacementWireStart.read,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
    loadU8,rawLoadU8,SvmState.readU8,red,side,state]
  simpa only [amount,lots,limit,fee,reduce,PlacementCostModel.signed,beq_iff_eq] using done

theorem invalid (bad : ¬validLeg x.leg = true) (msg snap : Bytes) (cash prior : Ptr) :
    amount msg snap cash prior x = none := by
  have no : PlacementPreview.sound x = false := by
    simp [PlacementPreview.sound,Bool.eq_false_iff.mpr bad]
  simp [amount,PlacementPreview.reserve,PlacementPreview.dimensions,no,guard]

end Program.PlacementWireQuote
