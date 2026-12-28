import CollectMark

namespace Program.CollectMargin
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio

/-! The program reads the price and rate on different sides of a
wide product. Derive both products without rounding the row. -/
def compute (p a n : Ptr) : SolanaM Unit := do
  Wide.product p n (← loadU64 a 135)
  Wide.times (p+16) p (← loadU16 a 177).toUInt64

structure Prepared (s t : SvmState) (p : Ptr) (x : Row) : Prop where
  valueAt : value t p = gross x
  weighted : value t (p+16) = weight x
  frame : Tail s t (p.toNat+32)

variable {s t : SvmState} {p a n : Ptr} {x : Row}

theorem half {m : Nat} (tail : Tail s t m) (lo : m ≤ p.toNat) (hi : p.toNat+2 ≤ 2^64) :
    t.readU16 p = s.readU16 p := by
  have addr : (p+1).toNat = p.toNat+1 := u64_add_ofNat_toNat_noWrap (k := 1) (by omega)
  rw [SvmState.readU16,SvmState.readU16,tail.keep p lo,tail.keep (p+1) (by omega)]

theorem run (hx : Portfolio.valid x = true) (qty : n.toNat = x.leg.q.natAbs)
    (priceAt : (s.readU64 (a+135)).toNat = price x)
    (rate : (s.readU16 (a+177)).toNat = x.initial.toNat)
    (sep : p.toNat+32 ≤ a.toNat) (reach : a.toNat+179 ≤ 2^64) :
    ∃ t, compute p a n s = .ok () t ∧ Prepared s t p x := by
  have addr : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have hi : (a+177).toNat = a.toNat+177 := u64_add_ofNat_toNat_noWrap (k := 177) (by omega)
  have fp : Fits p := by unfold Fits;omega
  have fq : Fits (p+16) := by unfold Fits;omega
  obtain ⟨u,op,pr⟩ := WideOperation.product s fp n (s.readU64 (a+135))
  rw [qty,priceAt] at pr
  have keep := stored pr (by omega : p.toNat+16 ≤ p.toNat+32)
  have eq : (u.readU16 (a+177)).toUInt64.toNat = x.initial.toNat := by
    rw [half keep (by omega) (by omega),UInt16.toNat_toUInt64,rate]
  obtain ⟨t,last,w⟩ := WideOperation.times u fq p (u.readU16 (a+177)).toUInt64
  have lim : weight x < 2^128 := by have := (products hx).2;omega
  unfold weight gross at lim
  rw [pr.eq,eq,Nat.mod_eq_of_lt lim] at w
  refine ⟨t,?_,(w.other fp (.inr (by omega))).trans pr.eq,w.eq,keep.thenTail (stored w (by omega))⟩
  have read : loadU64 a 135 s = .ok (s.readU64 (a+135)) s := rfl
  have rateRead : loadU16 a 177 u = .ok (u.readU16 (a+177)) u := rfl
  rw [compute,CollectBounds.step read]
  exact (bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨_,_,rateRead,last⟩⟩

end Program.CollectMargin
