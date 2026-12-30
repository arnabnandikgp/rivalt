import TickScratch
import CollectSequence

namespace Program.TickCompute
open LeanSVM LeanSVM.Verify Venue WideMemory OwnerEvents TickIndex TickScratch

def compute (m width : Ptr) : SolanaM (Ptr × Ptr) := do
  SolanaM.require (width > 0 && width ≤ 1000000000000000) 6021
  let q ← loadU64 m 27
  SolanaM.require (amount q > 0 && amount q ≤ 100000000) 6021
  let b ← stackAlloc 48
  init b m (amount q) width
  Tick.quotient (b+32) (b+16) b (decide (short q) != (← Wide.sign (m+43)))
  return (b,q)

structure Result (s t : SvmState) (width : Ptr) (x : Venue.Tick.Member) : Prop where
  floor : value t (base s+32) = WideDivide.pack (index x width)
  quiet : traceOf t = traceOf s
  level : t.stackSp.toNat+80 = s.stackSp.toNat
  keep : ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat → t.mem p = s.mem p

variable {s : SvmState} {m width : Ptr} {x : Venue.Tick.Member}

theorem run (room : Space s m) (h : Linked s m width x) :
    ∃ t, compute m width s = .ok (base s,s.readU64 (m+27)) t ∧ Result s t width x := by
  let b := base s
  let z := {s with stackSp := b}
  have link : Linked z m width x := ⟨h.quantity,h.weight,h.live,h.widthOk⟩
  obtain ⟨c,top⟩ := cells room
  obtain ⟨u,op,r⟩ := prepare link c
  have sp : u.stackSp = b := r.sp
  have check : 0 < value u b ∧ value u b < 2^126 := by
    rw [r.den]
    have := limits h
    omega
  let q := s.readU64 (m+27)
  let sign := decide (short q) != decide (2^127 ≤ value s (m+43))
  obtain ⟨t,divide,out⟩ := TickQuotient.complete (layout c sp) check sign
  have guardW : SolanaM.require (width > 0 && width ≤ 1000000000000000) 6021 s = .ok () s := by
    rw [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq]
    simp only [gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le]
    exact ⟨h.widthOk,trivial⟩
  have guardQ : SolanaM.require (amount q > 0 && amount q ≤ 100000000) 6021 s = .ok () s := by
    rw [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq]
    simp only [gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,(decode _).2,q,h.quantity]
    exact ⟨h.live,trivial⟩
  have step : Wide.sign (m+43) u = .ok (decide (2^127 ≤ value s (m+43))) u := by
    rw [WideOperation.sign,r.weight];rfl
  change init b m (amount q) width z = .ok () u at op
  change Tick.quotient (b+32) (b+16) b (decide (short q) != decide (2^127 ≤ value s (m+43))) u = .ok () t at divide
  refine ⟨t,?_,?_,out.quiet.trans r.quiet,?_,?_⟩
  · rw [compute,CollectSequence.bind guardW,
      CollectSequence.bind (show loadU64 m 27 s = .ok q s by rfl),CollectSequence.bind guardQ,
      CollectSequence.bind (show stackAlloc 48 s = .ok b z by rfl),CollectSequence.bind op,
      CollectSequence.bind step,CollectSequence.bind divide]
    rfl
  · have floor := out.floor
    rw [r.num,r.den] at floor
    unfold index
    rw [← numerator h]
    exact floor
  · rw [out.level,TickQuotient.buf,sp,UInt64.toNat_sub_of_le _ _
      (show (32:Ptr) ≤ b from UInt64.le_iff_toNat_le.mpr c.atLeast)]
    change (base s).toNat-32+80 = _
    have := c.atLeast
    omega
  · intro p above
    have cap := s.stackSp.toNat_lt
    have low : (TickQuotient.buf u).toNat = (base s).toNat-32 := by
      rw [TickQuotient.buf,sp,UInt64.toNat_sub_of_le _ _
        (show (32:Ptr) ≤ b from UInt64.le_iff_toNat_le.mpr c.atLeast)];rfl
    have s16 : (base s+16).toNat = (base s).toNat+16 :=
      u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
    have s32 : (base s+32).toNat = (base s).toNat+32 :=
      u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
    have b16 : (TickQuotient.buf u+16).toNat = (TickQuotient.buf u).toNat+16 :=
      u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
    refine (out.keep p ?_ ?_ ?_).trans (r.keep p ?_ ?_) <;> unfold Outside inSpanNat <;> omega

end Program.TickCompute
