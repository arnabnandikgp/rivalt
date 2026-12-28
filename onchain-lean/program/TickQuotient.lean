import TickDivide

namespace Program.TickQuotient
open LeanSVM LeanSVM.Verify Venue WideMemory WideOperation WideStep OwnerEvents

def buf (s : SvmState) := s.stackSp - 32

structure Layout (s : SvmState) (q x d : Ptr) : Prop where
  room : 32 ≤ s.stackSp.toNat
  scan : WideScan.Layout q (buf s) (buf s+16) x d
  xApart : Apart (buf s+16) x
  dApart : Apart (buf s+16) d

structure Output (s t : SvmState) (q x d : Ptr) (negative : Bool) : Prop where
  floor : value t q = WideDivide.pack ((if negative then -(value s x : Int) else value s x) / value s d)
  remainder : value t (buf s) = value s x % value s d
  sameX : value t x = value s x
  sameD : value t d = value s d
  level : t.stackSp = buf s
  quiet : traceOf t = traceOf s
  keep : ∀ p, Outside q p → Outside (buf s) p → Outside (buf s+16) p → t.mem p = s.mem p

variable {s t : SvmState} {q x d : Ptr}

theorem complete (h : Layout s q x d) (ok : 0 < value s d ∧ value s d < 2^126)
    (negative : Bool) :
    ∃ t, Tick.quotient q x d negative s = .ok () t ∧ Output s t q x d negative := by
  let z := {s with stackSp := buf s}
  have alloc : stackAlloc 32 s = .ok (buf s) z := rfl
  have l := h.scan
  obtain ⟨u,first,one⟩ := WideOperation.set z l.fa 1 0
  have den : value u d = value s d := one.other l.fd h.dApart
  have num : value u x = value s x := one.other l.fb h.xApart
  obtain ⟨t,body,f,quo,rem⟩ :=
    TickDivide.run l one.eq (by rw [den];exact ok) negative
  rw [num,den] at quo rem
  refine ⟨t,?_,quo,rem,(f.other l.fb l.qb l.rb).trans num,(f.other l.fd l.qd l.rd).trans den,
    f.level.trans one.level,f.quiet.trans one.quiet,
    fun p i j k => (f.keep p i j).trans (one.keep p k)⟩
  rw [TickDivide.parts]
  exact (bind_ok_iff ..).mpr ⟨_,_,alloc,(bind_ok_iff ..).mpr ⟨(),_,first,body⟩⟩

theorem accepted (h : Layout s q x d) (negative : Bool) :
    (∃ t, Tick.quotient q x d negative s = .ok () t) ↔
      0 < value s d ∧ value s d < 2^126 := by
  constructor
  · rintro ⟨t,op⟩
    let z := {s with stackSp := buf s}
    have alloc : stackAlloc 32 s = .ok (buf s) z := rfl
    have l := h.scan
    obtain ⟨u,first,one⟩ := WideOperation.set z l.fa 1 0
    have den : value u d = value s d := one.other l.fd h.dApart
    rw [TickDivide.parts,bind_ok_iff] at op
    obtain ⟨_,_,got,op⟩ := op
    rw [alloc] at got
    cases got
    rw [bind_ok_iff] at op
    obtain ⟨_,_,wrote,op⟩ := op
    rw [first] at wrote
    cases wrote
    obtain ⟨w,a,out⟩ := WideOperation.set u l.fq 0 0
    obtain ⟨v,b,rem⟩ := WideOperation.set w l.fr 0 0
    have init : WideDivide.init q (buf s) u = .ok () v :=
      (bind_ok_iff ..).mpr ⟨(),_,a,b⟩
    rw [TickDivide.body,bind_ok_iff] at op
    obtain ⟨_,_,setup,op⟩ := op
    rw [init] at setup
    cases setup
    rw [bind_ok_iff] at op
    obtain ⟨_,_,pass,_⟩ := op
    have ok := ((TickDivide.guard ..).mp pass).1
    rw [rem.other l.fd l.rd,out.other l.fd l.qd,den] at ok
    exact ok
  · intro ok
    obtain ⟨t,op,_⟩ := complete h ok negative
    exact ⟨t,op⟩

end Program.TickQuotient
