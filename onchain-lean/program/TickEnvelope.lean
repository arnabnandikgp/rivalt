import TickBacking

namespace Program.TickEnvelope
open LeanSVM LeanSVM.Verify Venue WideMemory TickCell
open FundScratch (Tail stored)
open GovernInput (Frame)
open CollectSequence (refused)

/-! Use the actual limbs and subtraction in the aggregate size guard.
The quantity check takes place before multiplication. -/
abbrev limit : Nat := 17014118346046923173168730371588410

theorem limbs (s : SvmState) (b : Ptr) :
    (s.readU64 (b+8) = 0 ∧ s.readU64 b ≤ 5671372782015 ↔ value s b ≤ 5671372782015) ∧
    (value s b ≤ 5671372782015 → (s.readU64 b).toNat = value s b) := by
  have := (s.readU64 b).toNat_lt
  simp only [value,WideValue.join,← UInt64.toNat_inj,UInt64.le_iff_toNat_le,UInt64.toNat_zero,
    show (5671372782015:Ptr).toNat = 5671372782015 by rfl]
  omega

theorem check {s : SvmState} {p : Ptr} (room : Room s p 64) (w : Ptr) :
    ∃ t, Frame s t 64 ∧ ∀ result u, Tick.envelope p s = .ok result u ↔
      Venue.Tick.envelope (cell s p w) = true ∧ result.toNat = (cell s p w).q.natAbs ∧ u = t := by
  let b := s.stackSp-64
  let r := {s with stackSp := b}
  have alloc : stackAlloc 64 s = .ok b r := rfl
  have d : b.toNat+64 = s.stackSp.toNat := TickBacking.stack s 64 room.stack
  have lo := room.above
  have top := room.fits
  have m : (b+16).toNat = b.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have n : (b+32).toNat = b.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have z : (b+48).toNat = b.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have j : (p+28).toNat = p.toNat+28 := u64_add_ofNat_toNat_noWrap (k := 28) (by omega)
  have fit : Fits (b+16) := by unfold Fits;omega
  have fit' : Fits (b+32) := by unfold Fits;omega
  obtain ⟨a,abs,one⟩ := FundSigned.absolute r (p := b) (by unfold Fits;omega) (p+12)
  let q := a.readU64 b
  let c := cell s p w
  have qty : value a b = c.q.natAbs := one.eq
  have test : (a.readU64 (b+8) == 0 && q ≤ 5671372782015) = true ↔ c.q.natAbs ≤ 5671372782015 := by
    rw [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,← qty]
    exact (limbs a b).1
  obtain ⟨x,set,two⟩ := WideOperation.set a fit 0xa15d09519be00000 0xa2
  obtain ⟨y,mul,three⟩ := WideOperation.times x fit (b+16) q
  obtain ⟨v,max,four⟩ := WideOperation.set y fit' 0x94af4f0d844d013a 0x346dc5d638865
  obtain ⟨u,sub,five⟩ := WideOperation.sub v fit' (b+32) (b+16)
  have first : Tail r u s.stackSp.toNat :=
    ((((stored one (by omega)).thenTail (stored two (by omega))).thenTail
      (stored three (by omega))).thenTail (stored four (by omega))).thenTail (stored five (by omega))
  obtain ⟨t,weight,six⟩ := FundSigned.absolute u (p := b+48) (by unfold Fits;omega) (p+28)
  have last := first.thenTail (stored six (by omega))
  refine ⟨t,⟨by rw [last.level];exact d,last.keep,last.quiet⟩,?_⟩
  intro result post
  rw [TickProof.envelope,Tick.envelope,CollectSequence.bind alloc,CollectSequence.bind abs,
    CollectSequence.bind (show loadU64 b 0 a = .ok q a by
      simp only [loadU64,rawLoadU64,UInt64.add_zero,q]),
    CollectSequence.bind (show loadU64 b 8 a = .ok (a.readU64 (b+8)) a by rfl)]
  by_cases ok : c.q.natAbs ≤ 5671372782015
  · have eq : q.toNat = c.q.natAbs := ((limbs a b).2 (qty ▸ ok)).trans qty
    have val : value t (b+48) = c.weight.natAbs := by
      have src : value u (p+28) = value s (p+28) :=
        unchanged (by unfold Fits;omega) (fun i ge _ => first.keep i (by omega))
      rw [six.eq,src];rfl
    have coeff : value x (b+16) = 3*10^21 := two.eq
    have bound : value v (b+32) = limit := four.eq
    have rest : value t (b+32) = limit - 3*10^21*c.q.natAbs := by
      rw [six.other fit' (by unfold Apart;omega),five.eq,bound,
        four.other fit (by unfold Apart;omega),three.eq,coeff,eq]
      unfold limit
      omega
    rw [test.mpr ok,CollectSequence.bind (show SolanaM.require true 6024 a = .ok () a by rfl),
      CollectSequence.bind set,CollectSequence.bind mul,CollectSequence.bind max,
      CollectSequence.bind sub,CollectSequence.bind weight,CollectSequence.bind (WideOperation.less t _ _)]
    change (SolanaM.require _ 6024 >>= fun _ => pure q : SolanaM Ptr) t = .ok result post ↔
      (c.q.natAbs ≤ 5671372782015 ∧ c.weight.natAbs ≤ limit-3*10^21*c.q.natAbs) ∧
        result.toNat = c.q.natAbs ∧ post = t
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,rest,val,Bool.not_eq_true',
      decide_eq_false_iff_not,Nat.not_lt,ok,true_and,exists_and_left,exists_eq_left,and_assoc]
    rw [← eq,UInt64.toNat_inj]
  · rw [Bool.eq_false_iff.mpr (mt test.mp ok),refused
      (show SolanaM.require false 6024 a = .err 6024 a by rfl)]
    simp only [c] at ok
    simp [ok]

end Program.TickEnvelope
