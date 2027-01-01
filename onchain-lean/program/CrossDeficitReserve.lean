import CrossDeficitWords

namespace Program.CrossDeficitReserve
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
open CrossDeficitWords (zero less)
variable {s t : SvmState} {p n total out : Ptr} {ls : List Nat}

def Rows (s : SvmState) (p : Ptr) (ls : List Nat) :=
  ∀ i (h : i < ls.length), (s.readU64 (p+UInt64.ofNat (96*i)+84)).toNat = ls[i]

theorem rowsTail {y : Nat} (h : Rows s p (y::ls)) : Rows s (p+96) ls := by
  intro i ok
  have eq := h (i+1) (by simpa)
  rw [List.getElem_cons_succ,Nat.mul_succ,Nat.add_comm,UInt64.ofNat_add,← UInt64.add_assoc] at eq
  exact eq

theorem safe (a b : Ptr) : a+b ≥ b ↔ a.toNat+b.toNat < 2^64 := by
  have := a.toNat_lt
  have := b.toNat_lt
  rw [ge_iff_le,UInt64.le_iff_toNat_le,UInt64.toNat_add]
  omega

theorem sum (h : Rows s p ls) (len : n.toNat = ls.length) :
    CrossDeficitPortfolio.reserved p n total s = .ok out t ↔
    out.toNat = total.toNat + ls.sum ∧ t = s := by
  induction ls generalizing p n total with
  | nil =>
    have empty := (zero n).mpr len
    subst n
    rw [CrossDeficitPortfolio.reserved,dite_eq_left rfl]
    change SvmStep.ok total s = SvmStep.ok out t ↔ _
    simp [UInt64.toNat_inj,eq_comm]
  | cons y ls ih =>
    rw [List.length_cons] at len
    have used : n ≠ 0 := fun e => by rw [(zero n).mp e] at len;omega
    have first : (s.readU64 (p+84)).toNat = y := by
      have a := h 0 (by simp)
      change (s.readU64 (p+0+84)).toNat = y at a
      rwa [UInt64.add_zero] at a
    rw [CrossDeficitPortfolio.reserved,dite_eq_right used,bind (RouteRule.wordLoad ..),
      bind_ok_iff,OwnerContext.one]
    have size : (n-1).toNat = ls.length := by rw [less n (by omega)];omega
    simp only [require_ok_iff,decide_eq_true_eq,safe,first,and_assoc,exists_and_left,
      exists_eq_left,ih (rowsTail h) size,List.sum_cons,UInt64.toNat_add]
    have := out.toNat_lt
    have := total.toNat_lt
    have small := (s.readU64 (p+84)).toNat_lt
    rw [first] at small
    by_cases fits : y+total.toNat < 2^64
    · rw [Nat.mod_eq_of_lt fits]
      rw [and_iff_right fits,Nat.add_comm y total.toNat,Nat.add_assoc]
    · omega

def entries (b : Bundle) :=
  (List.range (count b)).map fun i => (word b.ma.raw (238+96*i)).toNat

theorem mapped (im : BytesAt s p b.ma.raw.data) (fit : 162+96*count b ≤ b.ma.raw.data.length) :
    Rows s (p+154) (entries b) := by
  intro i ok
  simp only [entries,List.length_map,List.length_range] at ok
  simp only [entries,List.getElem_map,List.getElem_range]
  have eq : p+154+UInt64.ofNat (96*i)+84 = p+UInt64.ofNat (238+96*i) := by
    rw [UInt64.ofNat_add,← UInt64.add_assoc,UInt64.add_assoc p 154,UInt64.add_assoc p,UInt64.add_assoc 154,
      UInt64.add_comm (UInt64.ofNat (96*i)) 84,← UInt64.add_assoc 154,← UInt64.add_assoc p]
    rfl
  rw [eq,OwnerRead.wordAt im (238+96*i) (by omega)]

theorem checked (im : BytesAt s p b.ma.raw.data) (fit : 162+96*count b ≤ b.ma.raw.data.length)
    (len : n.toNat = count b) :
    CrossDeficitPortfolio.obligations p n s = .ok () t ↔
      count b ≤ 16 ∧ reserved b = (word b.ma.raw 91).toNat ∧ t = s := by
  have size : n.toNat = (entries b).length := by simp [entries,len]
  have here : s.readU64 (p+91) = word b.ma.raw 91 := OwnerRead.wordAt im 91 (by omega)
  rw [CrossDeficitPortfolio.obligations,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,len,and_assoc,
    exists_and_left,exists_eq_left]
  rw [bind_ok_iff]
  simp only [sum (mapped im fit) size,UInt64.toNat_zero,Nat.zero_add,and_assoc,
    exists_and_left,exists_eq_left,bind (RouteRule.wordLoad ..),here,require_ok_iff,beq_iff_eq]
  change count b ≤ 16 ∧ (∃ x : Ptr, x.toNat = reserved b ∧ x = word b.ma.raw 91 ∧ t = s) ↔ _
  refine and_congr_right fun _ => ⟨?_,?_⟩
  · rintro ⟨x,a,rfl,d⟩;exact ⟨a.symm,d⟩
  · exact fun ⟨a,d⟩ => ⟨_,a.symm,rfl,d⟩

end Program.CrossDeficitReserve
