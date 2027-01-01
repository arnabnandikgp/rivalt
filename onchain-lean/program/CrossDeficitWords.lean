import CrossDeficitWire
import CrossDeficitHolds

namespace Program.CrossDeficitWords
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind)
variable {s t : SvmState} {p n target fuel : Ptr} {ls : List Nat}

def ptr (p : Ptr) (i : Nat) := p + UInt64.ofNat (4*i)

structure Vector (s : SvmState) (p : Ptr) (ls : List Nat) : Prop where
  low : 0x400000000 ≤ p.toNat
  fit : p.toNat+4*ls.length < 2^64
  word : ∀ i x, ls[i]? = some x → (s.readU32 (ptr p i)).toNat = x

theorem zero (n : Ptr) : n = 0 ↔ n.toNat = 0 := by
  rw [← UInt64.toNat_inj,UInt64.toNat_zero]

theorem less (n : Ptr) (pos : 0 < n.toNat) : (n-1).toNat = n.toNat-1 := by
  rw [UInt64.toNat_sub_of_le,UInt64.toNat_one]
  exact UInt64.le_iff_toNat_le.mpr pos

theorem next (p : Ptr) (i : Nat) : ptr (p+4) i = ptr p (i+1) := by
  rw [ptr,ptr,Nat.mul_add,Nat.mul_one,Nat.add_comm,UInt64.ofNat_add,UInt64.add_assoc]
  rfl

theorem tail {v : Nat} (h : Vector s p (v::ls)) : Vector s (p+4) ls := by
  have fit := h.fit
  have := h.low
  rw [List.length_cons] at fit
  have inc : (p+4).toNat = p.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  refine ⟨by omega,by omega,fun i x hi => ?_⟩
  rw [next]
  exact h.word (i+1) x hi

theorem contains (h : Vector s p ls) (size : n.toNat = ls.length)
    (cap : n.toNat ≤ fuel.toNat) :
    CrossDeficitHold.contains p n target fuel s =
      .ok (if target.toNat ∈ ls then 1 else 0) s := by
  induction ls generalizing p n fuel with
  | nil =>
    have empty := (zero n).mpr size
    subst n
    rw [CrossDeficitHold.contains]
    split <;> simp
  | cons x ls ih =>
    rw [List.length_cons] at size
    have used : n ≠ 0 := fun e => by rw [(zero n).mp e] at size;omega
    have more : fuel ≠ 0 := fun e => by rw [(zero fuel).mp e] at cap;omega
    have i := h.fit
    rw [List.length_cons] at i
    have addr : inputAddr p 4 s = .ok p s :=
      inputAddr_ok (room:=4) h.low (by change p.toNat+4 < 2^64;omega) _
    have head : (s.readU32 p).toNat = x := by
      simpa [ptr] using h.word 0 x rfl
    have eq : (s.readU32 (p+0)).toUInt64 = target ↔ x = target.toNat := by
      rw [← UInt64.toNat_inj,UInt32.toNat_toUInt64,UInt64.add_zero,head]
    rw [CrossDeficitHold.contains,dite_eq_right more]
    simp only [beq_iff_eq,used,ite_false]
    rw [bind addr,bind (RouteRule.intLoad ..)]
    simp only [eq,List.mem_cons]
    by_cases same : x = target.toNat
    · rw [ite_eq_left same,ite_eq_left (Or.inl same.symm)]
      rfl
    · simp only [ite_eq_right same,or_iff_right (Ne.symm same)]
      exact ih (tail h) (by rw [less n (by omega)];omega)
        (by rw [less n (by omega),less fuel (by omega)];omega)

end Program.CrossDeficitWords
