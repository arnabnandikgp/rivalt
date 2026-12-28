import CollectLeg

namespace Program.CollectMagnitudes
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory OwnerImage GovernInput CollectLeg FundScratch

/-! The 48-byte scratch region holds the largest allowed basis,
the absolute basis and the absolute funding checkpoint. Only the
quantity bound is needed to construct those values without wrapping. -/
def prepare (b slot n : Ptr) : SolanaM Unit := do
  Wide.scale b
  Wide.times b b n
  Wide.abs (b+16) (slot+12)
  Wide.abs (b+32) (slot+28)

structure Space (s : SvmState) (slot : Ptr) : Prop where
  room : 48 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ slot.toNat
  fits : slot.toNat+76 ≤ 2^64

structure Cells (t : SvmState) (b slot : Ptr) (l : Risk.Leg) : Prop where
  sign : FundSigned.signed (value t (slot+12)) = l.basis
  limit : value t b = l.q.natAbs * 10^21
  basis : value t (b+16) = l.basis.natAbs
  checkpoint : value t (b+32) = l.checkpoint.natAbs

variable {s : SvmState} {slot n b : Ptr}

theorem build (sp : Space s slot) (level : b.toNat+48 = s.stackSp.toNat)
    (q : n.toNat = (leg s slot).q.natAbs) (lim : n.toNat ≤ 100000000) :
    ∃ t, prepare b slot n {s with stackSp := b} = .ok () t ∧
      Cells t b slot (leg s slot) ∧ Frame s t 48 := by
  have top := sp.above
  have endPos := sp.fits
  have j : (b+16).toNat = b.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have k : (b+32).toNat = b.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have a : (slot+12).toNat = slot.toNat+12 := u64_add_ofNat_toNat_noWrap (k := 12) (by omega)
  have c : (slot+28).toNat = slot.toNat+28 := u64_add_ofNat_toNat_noWrap (k := 28) (by omega)
  have fb : Fits b := by unfold Fits;omega
  have fj : Fits (b+16) := by unfold Fits;omega
  have fk : Fits (b+32) := by unfold Fits;omega
  have preserve {p : Ptr} (above : s.stackSp.toNat ≤ p.toNat)
      (fit : Fits p) {t : SvmState} (tail : Tail {s with stackSp := b} t s.stackSp.toNat) :
      value t p = value s p := unchanged fit (fun x lo _ => tail.keep _ (by omega))
  obtain ⟨u,first,set⟩ := FundRate.scale {s with stackSp := b} fb
  obtain ⟨v,second,mul⟩ := WideOperation.times u fb b n
  rw [set.eq,Nat.mod_eq_of_lt (by omega : 10^21*n.toNat < 2^128),Nat.mul_comm,q] at mul
  obtain ⟨w,third,abs⟩ := FundSigned.absolute v fj (slot+12)
  obtain ⟨t,last,cp⟩ := FundSigned.absolute w fk (slot+28)
  have tail1 := stored set (by omega : b.toNat+16 ≤ s.stackSp.toNat)
  have tail2 := tail1.thenTail (stored mul (by omega))
  have tail3 := tail2.thenTail (stored abs (by omega))
  have tail4 := tail3.thenTail (stored cp (by omega))
  have pa {t : SvmState} := preserve (p := slot+12) (t := t) (by omega) (by unfold Fits;omega)
  have pc := preserve (p := slot+28) (t := w) (by omega) (by unfold Fits;omega)
  rw [pa tail2] at abs
  rw [pc tail3] at cp
  refine ⟨_,?_,⟨?_,?_,?_,cp.eq⟩,?_,tail4.keep,tail4.quiet⟩
  · exact (bind_ok_iff ..).mpr ⟨(),_,first,(bind_ok_iff ..).mpr ⟨(),_,second,
      (bind_ok_iff ..).mpr ⟨(),_,third,last⟩⟩⟩
  · rw [pa tail4];rfl
  · rw [cp.other fb (.inr (by omega)),abs.other fb (.inr (by omega)),mul.eq]
  · rw [cp.other fj (.inr (by omega)),abs.eq];rfl
  · rw [tail4.level];exact level

end Program.CollectMagnitudes
