import PlacementBankWitness

namespace Program.PlacementSeekStep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}

theorem addr {x y : Ptr} (ok : inputAddr x 88 s = .ok y t) :
    y = x ∧ t = s := by
  simp only [inputAddr,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,eq,same⟩ := ok
  exact ⟨eq,same⟩

variable (h : BankObserved.Input s p xs len) (fr : Frame s t used)
include h fr

theorem skip (idx : i < xs.length) (dup : (descriptor xs i).isDup = true)
    (pos : n ≠ 0) (ok : Collect.seek (accPtr p xs i) q n t = .ok left u) :
    Collect.seek (accPtr p xs (i+1)) q (n-1) t = .ok left u := by
  have orig : t.mem (accPtr p xs i) ≠ ABI.nonDupMarker := by
    intro mark
    have eq := BankDescriptor.original h idx fr mark
    rw [dup] at eq
    contradiction
  let a := accPtr p xs i
  have byte : rawLoadU8 a t = .ok (t.mem a) t := rfl
  rw [Collect.seek,dite_eq_right pos] at ok
  cases checked : inputAddr a 88 t with
  | err code v =>
    rw [CollectSequence.refused checked] at ok
    contradiction
  | ok b v =>
    obtain ⟨same,eq⟩ := addr checked
    subst b v
    have next : AccountView.nextPassed a t = .ok (accPtr p xs (i+1)) t := by
      rw [AccountView.nextPassed_bind,CollectSequence.bind checked]
      exact BankWithdrawalCursor.next h fr idx
    rw [CollectSequence.bind checked,CollectSequence.bind byte,
      beq_eq_false_iff_ne.mpr orig] at ok
    exact (CollectSequence.bind next _).symm.trans ok

theorem step (idx : i < xs.length) (orig : (descriptor xs i).isDup = false)
    (target : KeyAt t q k) (pos : n ≠ 0) :
    Collect.seek (accPtr p xs i) q n t =
      if (record s p xs i).account.key == k then .ok n t
      else Collect.seek (accPtr p xs (i+1)) q (n-1) t := by
  rw [CollectSearch.single (BankWithdrawalSlot.entry h idx orig fr) target pos,
    BankWithdrawalSlot.following h idx orig fr]

end Program.PlacementSeekStep
