import PlacementSeekStep

namespace Program.PlacementSeekFound
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}
open PlacementSeekStep

def Found (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i num : Nat)
    (left : Ptr) (k : Key) :=
  0 < left.toNat ∧ left.toNat ≤ num ∧
  ∃ j, j = i+num-left.toNat ∧ (descriptor xs j).isDup = false ∧
    (record s p xs j).account.key = k ∧
    ∀ a, i ≤ a → a < j → (descriptor xs a).isDup = false → (record s p xs a).account.key ≠ k

theorem more (no : (descriptor xs i).isDup = false → (record s p xs i).account.key ≠ k)
    (hit : Found s p xs (i+1) num left k) : Found s p xs i (num+1) left k := by
  obtain ⟨pos,le,j,atIndex,orig,key,first⟩ := hit
  refine ⟨pos,by omega,j,by omega,orig,key,?_⟩
  intro a lo hi fresh
  by_cases eq : a = i
  · subst a
    exact no fresh
  · exact first a (by omega) hi fresh

variable (h : BankObserved.Input s p xs len) (fr : Frame s t used) (target : KeyAt t q k)
include h fr target

theorem found (size : n.toNat = num) (fits : i+num ≤ xs.length)
    (nz : left ≠ 0) (ok : Collect.seek (accPtr p xs i) q n t = .ok left u) :
    u = t ∧ Found s p xs i num left k := by
  induction num generalizing i n with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp size
    rw [z,Collect.seek,dite_eq_left rfl] at ok
    have fail : (0:Ptr) = left := (SvmStep.ok.inj ok).1
    exact (nz fail.symm).elim
  | succ num ih =>
    have pos : n ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at size;omega
    have sub : (n-1).toNat = num := by
      rw [UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,size];exact Nat.succ_pos _),
        size,show (1:Ptr).toNat = 1 by rfl];omega
    have idx : i < xs.length := by omega
    cases orig : (descriptor xs i).isDup with
    | true =>
      obtain ⟨eq,hit⟩ := ih (i:=i+1) sub (by omega) (skip h fr idx orig pos ok)
      exact ⟨eq,more (by simp [orig]) hit⟩
    | false =>
      rw [step h fr idx orig target pos] at ok
      simp only [beq_iff_eq] at ok
      split at ok
      next same =>
        obtain ⟨a,b⟩ := SvmStep.ok.inj ok
        subst left
        exact ⟨b.symm,by omega,by omega,i,by omega,orig,same,by intros;omega⟩
      next different =>
        obtain ⟨eq,hit⟩ := ih (i:=i+1) sub (by omega) ok
        exact ⟨eq,more (fun _ => different) hit⟩

end Program.PlacementSeekFound
