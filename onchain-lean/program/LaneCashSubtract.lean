import LaneCashCellCopy

namespace Program.LaneCashSubtract
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickDelta (leave)
open TickMemberActive (Fields)
open WideMemory (value Fits Stored)
open WideDivide (pack)
open CollectSequence (bind)
variable {s t u v : SvmState} {p m b : Ptr} {c d : Venue.Tick.Cell} {x : Venue.Tick.Member}

def subtract (b p m : Ptr) : SolanaM Unit := do
  Wide.sub (b+12) (p+12) (m+27)
  Wide.sub (b+28) (p+28) (m+43)
  Wide.sub (b+44) (p+44) (m+59)

structure Bounds (b p m : Ptr) : Prop where
  base : b.toNat+64 ≤ m.toNat
  upper : m.toNat+83 ≤ p.toNat
  cap : p.toNat+60 ≤ 2^64

theorem leg {a d : Int} (dest : Fits b) (first : value s p = pack a) (second : value s m = pack d) :
    WideOperation.Writes s (Wide.sub b p m) b (pack (a-d)) := by
  have op := WideOperation.sub s dest p m
  rw [first,second,CollectAmounts.difference] at op
  exact op

theorem run (h : Bounds b p m) (words : TickAdjust.Words s p c) (member : Fields s m x) :
    ∃ t, subtract b p m s = .ok () t ∧ TickAdjust.Frame s t b ∧
      TickAdjust.Words t b (leave c x) := by
  obtain ⟨base,upper,cap⟩ := h
  have bi (i : Nat) (le : i ≤ 44) : (b+UInt64.ofNat i).toNat = b.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have i : (b+12).toNat = b.toNat+12 := bi 12 (by decide)
  have j : (b+28).toNat = b.toNat+28 := bi 28 (by decide)
  have k : (b+44).toNat = b.toNat+44 := bi 44 (by decide)
  have pi : (p+28).toNat = p.toNat+28 := u64_add_ofNat_toNat_noWrap (k:=28) (by omega)
  have pj : (p+44).toNat = p.toNat+44 := u64_add_ofNat_toNat_noWrap (k:=44) (by omega)
  have mi : (m+43).toNat = m.toNat+43 := u64_add_ofNat_toNat_noWrap (k:=43) (by omega)
  have mj : (m+59).toNat = m.toNat+59 := u64_add_ofNat_toNat_noWrap (k:=59) (by omega)
  have fits (a : Ptr) (lt : a.toNat+16 ≤ 2^64) : Fits a := lt
  obtain ⟨u,op1,first⟩ := leg (fits (b+12) (by omega)) words.qty member.qty
  have away {a d : Ptr} {v : Nat} {s t : SvmState} (put : Stored s t d v)
      (fit : a.toNat+16 ≤ 2^64) (lo : d.toNat+16 ≤ a.toNat) :
      value t a = value s a := put.other fit (.inl lo)
  obtain ⟨v,op2,second⟩ := leg (fits (b+28) (by omega))
    ((away (a:=p+28) first (by omega) (by omega)).trans words.wt)
    ((away (a:=m+43) first (by omega) (by omega)).trans member.weight)
  have fixed (a : Ptr) (fit : a.toNat+16 ≤ 2^64) (lo : b.toNat+44 ≤ a.toNat) :
      value v a = value s a :=
    (away second fit (by omega)).trans (away first fit (by omega))
  obtain ⟨t,op3,third⟩ := leg (fits (b+44) (by omega))
    ((fixed (p+44) (by omega) (by omega)).trans words.funds)
    ((fixed (m+59) (by omega) (by omega)).trans member.cash)
  have one := first.eq
  have two := second.eq
  refine ⟨t,by rw [subtract,bind op1,bind op2,op3],⟨?_,
    third.quiet.trans (second.quiet.trans first.quiet),
    third.level.trans (second.level.trans first.level)⟩,?_,?_,third.eq⟩
  · intro a out
    exact (third.keep _ (by unfold WideMemory.Outside inSpanNat;omega)).trans
      ((second.keep _ (by unfold WideMemory.Outside inSpanNat;omega)).trans
        (first.keep _ (by unfold WideMemory.Outside inSpanNat;omega)))
  · rw [third.other (fits (b+12) (by omega)) (.inr (by omega)),
      second.other (fits (b+12) (by omega)) (.inr (by omega))]
    exact one
  · rw [third.other (fits (b+28) (by omega)) (.inr (by omega))]
    exact two

end Program.LaneCashSubtract
