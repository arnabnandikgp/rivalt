import TickExit

namespace Program.TickDebited
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickStore TickDelta TickCounter TickInspect TickPost TickBody TickExit

variable {s t : SvmState} {a m : Ptr} {i : Nat} {raw : Raw} {x : Venue.Tick.Member}
    (h : AtCell s a m i raw x) (v : valid (entry raw i) x.q)
    (live : occupied raw i) (yes : admit (entry raw i) x (s.readU64 (m+19)).toNat)

include h v live yes in
theorem changed :
    ∃ t, Result s t a i raw (leave (entry raw i) x) ∧
      ∀ u, stores s a m i s = .ok () u ↔ valid (leave (entry raw i) x) x.q ∧ u = t := by
  let c := entry raw i
  let d := leave c x
  let p := ptr a i
  let n := s.readU32 p
  let w := s.readU64 (wholeAt a i)
  let funds := s.readU64 (m+75)
  have current : cell s p w = c := TickCell.decoded h.data h.size h.off
  have num : n.toNat = c.count := congrArg Venue.Tick.Cell.count current
  have gen : (s.readU64 (p+4)).toNat = c.generation := congrArg Venue.Tick.Cell.generation current
  have whole : (w.toNat : Int) = c.whole := congrArg Venue.Tick.Cell.whole current
  have pos : 0 < c.count := yes.1
  have ge : x.cash/Portfolio.unit ≤ c.whole := yes.2.2.2
  have paid : (funds.toNat : Int) = x.cash/Portfolio.unit := h.whole
  have diff : ((w-funds).toNat : Int) = d.whole := by
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega))]
    change _ = c.whole-x.cash/Portfolio.unit
    omega
  have count : (n-1).toNat = d.count := by
    rw [UInt32.toNat_sub_of_le _ _ (UInt32.le_iff_toNat_le.mpr (by rw [UInt32.toNat_one];omega)),
      UInt32.toNat_one,num]
    rfl
  have words : TickAdjust.Words s p c := by rw [← current];exact TickAdjust.read ..
  have mask : (s.readU64 (a+33)).toNat = Wire.read raw.data 33 8 :=
    read64 h.data 33 (by rw [h.size];decide)
  have units : (w-funds).toNat = (d.whole%2^64).toNat := by
    have := (w-funds).toNat_lt
    omega
  have plan : Plan s a m i raw c d x (n-1) (w-funds) false (n == 1) := by
    refine ⟨layout h.data h.size h.off,h.sep,mask,words,h.member,gen,count,units,by simp,?_,?_,rfl,rfl,rfl⟩
    · intro _
      rw [beq_iff_eq,← UInt32.toNat_inj,UInt32.toNat_one,num]
      change _ ↔ c.count-1 = 0
      omega
    · intro _ _
      exact live.trans (decide_eq_true pos)
  have bounds := TickRemainder.bounded v h.limits
  have money := v.2.2.1
  simp only [Venue.Tick.backed,Bool.and_eq_true,decide_eq_true_eq] at money
  have hold := h.limits.funds
  have cash := yes.2.2.1
  have fits : FitsCell d := by
    refine ⟨bounds.2.2.2.2.1,bounds.2.2.2.2.2.1,?_⟩
    change 0 ≤ (entry raw i).cash-x.cash ∧ (entry raw i).cash-x.cash < 2^128
    unfold Portfolio.unit at money
    omega
  obtain ⟨t,res,run⟩ := TickBody.checked plan fits diff h.limits h.stack h.lo none
  refine ⟨t,res,?_⟩
  intro u
  exact (run u).trans (by simp [ceiling,d,c])

end Program.TickDebited
