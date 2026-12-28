import GovernWords

namespace Program.GovernWrites
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernRoute GovernCheck
open OwnerPair (message program)
open GovernRisk
open GovernWords

/-! Carry all three images through five stores, in execution order. -/

structure Three (s t : SvmState) (mp sp ap : Ptr) (x y z : Bytes) : Prop where
  market : BytesAt t mp x
  state : BytesAt t sp y
  risk : BytesAt t ap z
  first : mp.toNat+x.length ≤ sp.toNat
  last : sp.toNat+y.length ≤ ap.toNat
  frame : ∀ a, ¬inSpanNat mp x.length a → ¬inSpanNat sp y.length a →
    ¬inSpanNat ap z.length a → t.mem a = s.mem a
  quiet : traceOf t = traceOf s

theorem marketStep {s t u : SvmState} {mp sp ap : Ptr} {x y z w : Bytes}
    (r : Three s t mp sp ap x y z) (h : StoreImage.Updated t u mp w)
    (len : w.length = x.length) :
    Three s u mp sp ap w y z := by
  have first := r.first
  have last := r.last
  refine ⟨h.data,OwnerDual.carry r.state h ?_,OwnerDual.carry r.risk h ?_,
    by omega,by omega,?_,h.quiet.trans r.quiet⟩
  · intro a b c
    unfold inSpanNat at *
    omega
  · intro a b c
    unfold inSpanNat at *
    omega
  · intro a hx hy hz
    exact (h.frame a hx).trans (r.frame a (by rw [← len];exact hx) hy hz)

theorem stateStep {s t u : SvmState} {mp sp ap : Ptr} {x y z w : Bytes}
    (r : Three s t mp sp ap x y z) (h : StoreImage.Updated t u sp w)
    (len : w.length = y.length) :
    Three s u mp sp ap x w z := by
  have first := r.first
  have last := r.last
  refine ⟨OwnerDual.carry r.market h ?_,h.data,OwnerDual.carry r.risk h ?_,
    by omega,by omega,?_,h.quiet.trans r.quiet⟩
  · intro a b c
    unfold inSpanNat at *
    omega
  · intro a b c
    unfold inSpanNat at *
    omega
  · intro a hx hy hz
    exact (h.frame a hy).trans (r.frame a hx (by rw [← len];exact hy) hz)

theorem riskStep {s t u : SvmState} {mp sp ap : Ptr} {x y z w : Bytes}
    (r : Three s t mp sp ap x y z) (h : StoreImage.Updated t u ap w)
    (len : w.length = z.length) :
    Three s u mp sp ap x y w := by
  have first := r.first
  have last := r.last
  refine ⟨OwnerDual.carry r.market h ?_,OwnerDual.carry r.state h ?_,h.data,
    by omega,by omega,?_,h.quiet.trans r.quiet⟩
  · intro a b c
    unfold inSpanNat at *
    omega
  · intro a b c
    unfold inSpanNat at *
    omega
  · intro a hx hy hz
    exact (h.frame a hz).trans (r.frame a hx hy (by rw [← len];exact hz))

def posted (s : SvmState) (mp sp ap : Ptr) (bps : UInt16) (n q : UInt64) :=
  (GovernRevision.revisions (GovernRevision.terms s mp ap bps) sp ap n n).writeU64 (ap+230) q

def marketBytes (m : Raw) (b : Nat) := put m.data 81 (encode 2 b)
def stateBytes (st : Raw) (n : UInt64) := write64 st.data 42 n
def riskBytes (a : Raw) (b : Nat) (n q : UInt64) :=
  write64 (put (write64 a.data 169 n) 179 (encode 2 b)) 230 q

theorem writes {s : SvmState} {mp sp ap ip : Ptr} {m st a : Raw} {ix : Bytes}
    (im : Views s mp sp ap ip m st a ix) (v : UInt16) (n q : UInt64) :
    Three s (posted s mp sp ap v n q) mp sp ap (marketBytes m v.toNat)
      (stateBytes st n) (riskBytes a v.toNat n q) := by
  have ms := im.ms
  have ss := im.ss
  have rs := im.rs
  have beg : Three s s mp sp ap m.data st.data a.data :=
    ⟨im.market,im.state,im.risk,by rw [ms];exact im.first,by rw [ss];exact im.last,
      fun _ _ _ _ => rfl,rfl⟩
  have fit : 179 + (encode 2 v.toNat).length ≤ a.data.length := by rw [width];omega
  have l1 := (overwrite m.data (encode 2 v.toNat) 81 (by rw [width];omega)).1
  have l2 := (overwrite a.data _ _ fit).1
  have one := marketStep beg (OwnerDual.half beg.market 81 v (by omega)) l1
  have two := riskStep one (OwnerDual.half one.risk 179 v (by omega)) l2
  have three := stateStep two (StoreImage.word two.state 42 n (by omega))
    (length64 _ _ _ (by omega))
  have l4 := length64 (put a.data 179 (encode 2 v.toNat)) 169 n (by omega)
  have four := riskStep three (StoreImage.word three.risk 169 n (by omega)) l4
  have five := riskStep four (StoreImage.word four.risk 230 q (by omega))
    (length64 _ _ _ (by omega))
  unfold riskBytes
  rw [show write64 a.data 169 n = put a.data 169 (encode 8 n.toNat) from rfl,
    OwnerDual.reversePut _ _ _ _ _ (by rw [width];decide) fit]
  exact five

end Program.GovernWrites
