import TickCellGuard

namespace Program.TickBacking
open LeanSVM LeanSVM.Verify Venue WideMemory TickCell CollectSequence
open FundScratch (Tail stored)
open GovernInput (Frame)

/-! The first check prevents subtraction from wrapping. The residual
afterwards must fit the sum of strictly sub-atom fractions. -/
def low (s : SvmState) (p w : Ptr) :=
  w.toNat ≤ 10^15 ∧ value s (p+44) ≤ 10^27 ∧ w.toNat*10^12 ≤ value s (p+44)

def high (s : SvmState) (p w : Ptr) :=
  value s (p+44)-w.toNat*10^12 ≤ (s.readU32 p).toNat*999999999999

theorem rule (s : SvmState) (p w : Ptr) :
    Venue.Tick.backed (cell s p w) = true ↔ low s p w ∧ high s p w := by
  simp only [Venue.Tick.backed,Bool.and_eq_true,decide_eq_true_eq]
  simp [cell,Portfolio.unit,low,high]
  omega

theorem stack (s : SvmState) (n : Nat) (room : n ≤ s.stackSp.toNat) :
    (s.stackSp-UInt64.ofNat n).toNat+n = s.stackSp.toNat := by
  have cap := s.stackSp.toNat_lt
  have eq : (UInt64.ofNat n).toNat = n := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega)),eq]
  omega

theorem check {s : SvmState} {p : Ptr} (room : Room s p 48) (w : Ptr) :
    ∃ t, Frame s t 48 ∧ ∀ u, Tick.backed p w s = .ok () u ↔
      Venue.Tick.backed (cell s p w) = true ∧ u = t := by
  let b := s.stackSp-48
  let r := {s with stackSp := b}
  have alloc : stackAlloc 48 s = .ok b r := rfl
  have d : b.toNat+48 = s.stackSp.toNat := stack s 48 room.stack
  have lo := room.above
  have top := room.fits
  have m : (b+16).toNat = b.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have n : (b+32).toNat = b.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have j : (p+44).toNat = p.toNat+44 := u64_add_ofNat_toNat_noWrap (k := 44) (by omega)
  have fit : Fits (b+16) := by unfold Fits;omega
  obtain ⟨a,cap,one⟩ := WideOperation.set r (p := b) (by unfold Fits;omega) 0x9fd0803ce8000000 0x33b2e3c
  obtain ⟨c,mul,two⟩ := WideOperation.product a fit w 1000000000000
  have first : Tail r c s.stackSp.toNat :=
    (stored one (by omega)).thenTail (stored two (by omega))
  have maximum : value c b = 10^27 :=
    (two.other (by unfold Fits;omega) (by unfold Apart;omega)).trans one.eq
  have funds : value c (p+44) = value s (p+44) :=
    unchanged (by unfold Fits;omega) (fun i ge _ => first.keep i (by omega))
  have whole : value c (b+16) = w.toNat*10^12 := two.eq
  have test : (w ≤ 1000000000000000 && !decide (value c b < value c (p+44)) &&
      !decide (value c (p+44) < value c (b+16))) = true ↔ low s p w := by
    simp only [low,maximum,funds,whole,Bool.and_eq_true,Bool.not_eq_true',decide_eq_true_eq,
      decide_eq_false_iff_not,UInt64.le_iff_toNat_le,show (1000000000000000:Ptr).toNat = 10^15 by rfl]
    omega
  obtain ⟨x,sub,three⟩ := WideOperation.sub c fit (p+44) (b+16)
  have mid := first.thenTail (stored three (by omega))
  have count : x.readU32 p = s.readU32 p :=
    MemBytes.readU32_of_mem_eq (by omega) (fun i ge _ => mid.keep i (by omega))
  obtain ⟨t,prod,four⟩ := WideOperation.product x (p := b+32) (by unfold Fits;omega)
    (s.readU32 p).toUInt64 999999999999
  have last := mid.thenTail (stored four (by omega))
  refine ⟨t,⟨by rw [last.level];exact d,last.keep,last.quiet⟩,?_⟩
  intro u
  rw [rule,Tick.backed,CollectSequence.bind alloc,CollectSequence.bind cap,CollectSequence.bind mul,
    CollectSequence.bind (WideOperation.less c _ _),CollectSequence.bind (WideOperation.less c _ _)]
  by_cases ok : low s p w
  · have rest : value t (b+16) = value s (p+44)-w.toNat*10^12 := by
      rw [four.other fit (by unfold Apart;omega),three.eq,funds,whole]
      have lim := size s (p+44)
      unfold low at ok
      omega
    have upper : value t (b+32) = (s.readU32 p).toNat*999999999999 := by
      rw [four.eq,UInt32.toNat_toUInt64];rfl
    rw [test.mpr ok,CollectSequence.bind
      (show SolanaM.require true 6013 c = .ok () c by rfl),CollectSequence.bind sub,
      CollectSequence.bind (show loadU32 p 0 x = .ok (s.readU32 p) x by
        simp only [loadU32,rawLoadU32,UInt64.add_zero,count]),
      CollectSequence.bind prod,CollectSequence.bind (WideOperation.less t _ _)]
    simp only [require_ok_iff,rest,upper,Bool.not_eq_true',decide_eq_false_iff_not,ok,true_and,high]
    rw [Nat.not_lt]
  · rw [Bool.eq_false_iff.mpr (mt test.mp ok),CollectSequence.refused
      (show SolanaM.require false 6013 c = .err 6013 c by rfl)]
    simp [ok]

end Program.TickBacking
