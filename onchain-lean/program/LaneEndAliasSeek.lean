import LaneEndMarkers

namespace Program.LaneEndAliasSeek
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts LaneEndResidual GovernInput
open BankTable (descriptor record)
variable {p len q n seen fault : Ptr} {xs : List SerializedAccSpec} {i used num : Nat}
    (h : BankObserved.Input s p xs len) (frame : Frame s t used)
open LaneEndCursor
variable {id : Key} (keyAt : AccountImage.KeyAt t q id)

def Hit (xs : List SerializedAccSpec) (i : Nat) (s : SvmState) (p a : Ptr) (id : Key) :=
  ∃ j, i < j ∧ j < xs.length ∧ (descriptor xs j).isDup = false ∧
    (record s p xs j).account.key = id ∧ a = accPtr p xs j

include h frame

theorem skip (next : i+1 < xs.length) (alias : (descriptor xs (i+1)).isDup = true)
    (nz : n ≠ 0) :
    seek (accPtr p xs i) q n fault t = seek (accPtr p xs (i+1)) q (n-1) fault t := by
  have mark : rawLoadU8 (accPtr p xs (i+1)) t = .ok (t.mem (accPtr p xs (i+1))) t := rfl
  have no : ¬(t.mem (accPtr p xs (i+1)) == ABI.nonDupMarker) = true := by
    intro yes
    have orig := BankDescriptor.original h next frame (beq_iff_eq.mp yes)
    rw [alias] at orig
    contradiction
  rw [seek,dite_eq_right nz,MakerClock.bind (BankWithdrawalCursor.next h frame (by omega)),
    MakerClock.bind mark,ite_eq_right no]

include keyAt
attribute [local irreducible] Hit

theorem search (enough : i+1+num ≤ xs.length) (eq : n.toNat = num) (fault : Ptr) :
    seek (accPtr p xs i) q n fault t = .err fault t ∨
      ∃ a, seek (accPtr p xs i) q n fault t = .ok a t ∧ Hit xs i s p a id := by
  induction num generalizing i n with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp eq
    rw [z,seek,dite_eq_left rfl]
    exact .inl rfl
  | succ num ih =>
    obtain ⟨nz,left⟩ := decrease eq
    have next : i+1 < xs.length := by omega
    have rest :
        seek (accPtr p xs (i+1)) q (n-1) fault t = .err fault t ∨
        ∃ a, seek (accPtr p xs (i+1)) q (n-1) fault t = .ok a t ∧ Hit xs i s p a id := by
      rcases ih (i:=i+1) (n:=n-1) (by omega) left with err|⟨a,done,hit⟩
      · exact .inl err
      · rw [Hit] at hit
        obtain ⟨j,lo,hi,same⟩ := hit
        exact .inr ⟨a,done,by rw [Hit];exact ⟨j,by omega,hi,same⟩⟩
    cases flag : (descriptor xs (i+1)).isDup with
    | true =>
      rw [skip h frame next flag nz]
      exact rest
    | false =>
      rw [searchStep h frame keyAt next flag nz]
      split
      · rename_i yes
        exact .inr ⟨_,rfl,by rw [Hit];exact ⟨i+1,by omega,next,flag,beq_iff_eq.mp yes,rfl⟩⟩
      · exact rest

end Program.LaneEndAliasSeek
