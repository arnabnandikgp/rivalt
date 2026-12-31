import PlacementSeekCalls
import TickSelect

namespace Program.PlacementSeekWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}
variable {idx bits old pid id : Ptr}
open PlacementBankTail (count)
open PlacementSeekMask
open CollectLookup (mark)
variable {ctx out bound : Ptr}

theorem addr {x y : Ptr} (ok : inputAddr x bound s = .ok y t) :
    y = x ∧ t = s := by
  simp only [inputAddr,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,eq,same⟩ := ok
  exact ⟨eq,same⟩

theorem kept (fr : Frame s t used) (space : ctx.toNat+40 ≤ s.stackSp.toNat) :
    Frame s (mark t ctx idx) used := by
  have limit := s.stackSp.toNat_lt
  have pos : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  refine ⟨fr.level,?_,fr.trace⟩
  intro j hi
  rw [← fr.keep j hi]
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

variable (h : BankObserved.Input s p xs len) (fr : Frame s t used)
include h fr

theorem advance (size : n.toNat = num) (fit : i+num ≤ xs.length) :
    Input.skipAccounts (accPtr p xs i) n t = .ok (accPtr p xs (i+num)) t := by
  induction num generalizing n i with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp size
    rw [z,Input.skipAccounts,dite_eq_left rfl];rfl
  | succ num ih =>
    have pos : n ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at size;omega
    have sub : (n-1).toNat = num := by
      rw [UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,size];exact Nat.succ_pos _),
        size,show (1:Ptr).toNat = 1 by rfl];omega
    rw [Input.skipAccounts,dite_eq_right pos,bind_ok_iff]
    refine ⟨_,_,BankWithdrawalCursor.next h fr (by omega),?_⟩
    rw [show i+num.succ = i+1+num by omega]
    exact ih sub (by omega)

theorem window (fit : 10+idx.toNat < xs.length) (space : ctx.toNat+40 ≤ s.stackSp.toNat)
    (ok : (Input.skipAccounts (accPtr p xs 10) idx >>= fun a => inputAddr a bound)
      (mark t ctx idx) = .ok out u) :
    out = accPtr p xs (10+idx.toNat) ∧ u = mark t ctx idx := by
  have frame := kept (idx:=idx) fr space
  have seek := advance h frame (n:=idx) (i:=10) rfl (by omega)
  rw [CollectSequence.bind seek] at ok
  exact addr ok

end Program.PlacementSeekWindow
