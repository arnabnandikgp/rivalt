import PlacementAttemptOutcome
import PlacementSeekComplete

namespace Program.PlacementAliasSearch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementSeekMask (Original AtKey)
open PlacementPackedCheck (step)
open PlacementPackedTrailer (rev answer)
open CollectSequence (bind)
open AccountImage (KeyAt)
variable {s t u v w z : SvmState} {p len height mask i q pid id clock : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {k : Key} {used : Nat}

theorem position {a : Ptr} (op : PlacementExtras.position a pid t = .ok () u) : u = t := by
  simp only [PlacementExtras.position,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,requireKeyEq_ok_iff,
    AccountView.dataLen,loadU64_ok_iff,loadU8_ok_iff,require_ok_iff] at op
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,_,rfl⟩ := op
  rfl

variable (bank : BankObserved.Input s p xs len) (fr : Frame s t used)
    (many : 10 ≤ xs.length) (target : KeyAt t q k)
include bank fr many target

theorem seek (op : PackedWitness.seek (accPtr p xs 10) (count xs) q pid 0 t = .ok mask u) :
    u = t := by
  simp only [PackedWitness.seek,bind_ok_iff,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,bne_iff_ne,pubkeyEq_ok_iff] at op
  obtain ⟨r,v,search,_,_,⟨⟨nz,_⟩,rfl⟩,a,w,skip,_,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,_,rfl⟩ := op
  obtain ⟨rfl,hit⟩ := PlacementSeekMask.selected bank fr many target nz search
  have right := PlacementSeekWindow.advance bank fr (n:=count xs-r) (i:=10) rfl (Nat.le_of_lt hit.1)
  rw [right] at skip
  cases skip
  rfl

theorem creation (a : Ptr) (cap : xs.length ≤ 74)
    (op : PackedWitness.creation a id (accPtr p xs 10) (count xs) q pid 0 t = .ok mask u) :
    Original xs mask ∧ u = t := by
  refine ⟨PlacementSeekCalls.creation bank fr many target a cap op,?_⟩
  simp only [PackedWitness.creation,bind_ok_iff,loadU64_ok_iff,require_ok_iff] at op
  obtain ⟨_,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,hit⟩ := op
  exact seek bank fr many target hit

theorem index (op : PlacementExtras.index (accPtr p xs 10) (count xs) q pid t = .ok i u) :
    AtKey s p xs k i ∧ u = t := by
  refine ⟨PlacementSeekCalls.index bank fr many target op,?_⟩
  simp only [PlacementExtras.index,bind_ok_iff,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,bne_iff_ne] at op
  obtain ⟨r,v,search,_,_,⟨⟨nz,_⟩,rfl⟩,a,w,skip,_,_,check,_,rfl⟩ := op
  obtain ⟨rfl,hit⟩ := PlacementSeekMask.selected bank fr many target nz search
  have right := PlacementSeekWindow.advance bank fr (n:=count xs-r) (i:=10) rfl (Nat.le_of_lt hit.1)
  rw [right] at skip
  cases skip
  exact position check

end Program.PlacementAliasSearch
