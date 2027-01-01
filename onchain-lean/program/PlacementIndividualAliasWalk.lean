import PlacementIndividualAliasBlock

namespace Program.PlacementIndividualAliasWalk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasWindow (Window)
open CollectView (Effect)
open CollectRows (Book)
open PlacementCrossFrame (Frame)
open CollectSerialized (slot)
open Portfolio (Row)
open PlacementPreview (sound)
open PlacementAppend (Balance)
variable {b : Book} {ys : List Row} {risk : Raw} {target : Ptr}

open PlacementIndividualAliasBase (Base Rows high)
open PlacementCrossPosition (valid position cost price)

open PlacementCrossFlag (restrict idle clear)
open PlacementCrossSibling (handle record)

open PlacementCrossVisit (ordinal step branch select)
open PlacementCrossPrefix (spent)

open PlacementCrossWalk (block walk)
variable {k : Nat}

open PlacementIndividualAliasBlock (Through group)

theorem start (h : Base s t p xs len b m)
    (ok : PlacementTotals.start (b.ctx+160) t = .ok () u) :
    Through s u p xs len b m target 0 := by
  have hi := high h
  have point := PlacementCrossFrame.pos hi
  obtain ⟨v,run,frame,out⟩ := PlacementAppend.reset t
    (show PlacementArea.Space (b.ctx+160) by unfold PlacementArea.Space;omega)
  rw [run] at ok
  cases ok
  exact ⟨by rw [spent];exact PlacementIndividualAliasBase.update h frame,
    [],out,by simp,by simp⟩

theorem checked (h : Base s t p xs len b m)
    (room : 240*n.toNat ≤ t.stackSp.toNat) (cap : n.toNat ≤ 16)
    (ok : walk b.ctx b.p target n t = .ok () u) :
    Base s u p xs len b (m+spent b target n.toNat) := by
  have level := h.win.view.frame.level
  have space : m+240*n.toNat ≤ s.stackSp.toNat := by omega
  simp only [walk,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨y,init,v,first,w,second,z,third,last⟩ := ok
  have zero : Through s y p xs len b m target (min n.toNat 0) := by
    rw [Nat.min_zero];exact start h init
  have one := group (i:=0) space (by decide) zero first
  have two := group (i:=4) space (by decide) one second
  have three := group (i:=8) space (by decide) two third
  have four := group (i:=12) space (by decide) three last
  rw [Nat.min_eq_left (show n.toNat ≤ 12+4 from cap)] at four
  exact four.current

end Program.PlacementIndividualAliasWalk
