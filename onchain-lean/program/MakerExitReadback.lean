import MakerExitSigned
import MakerReadback

namespace Program.MakerExitReadback
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitRoute MakerExitBound MakerExitLookup
open MakerExitRequest (registrationSeeds marginSeeds authorized)
open BankWire
open BankTable (descriptor)
open MakerWire (row)
open MakerExitBank MakerExitAccess
variable (h : Context s p xs len e keys)
variable {post : SvmState} {rr mm : Raw} {code : Ptr}
open MakerExitSigned
open MakerSigned (rows)

def Writes (i : Nat) := i = 1 ∨ i = 2

abbrev Saved (t post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (rr mm : Raw) :=
  MakerExitWrite.Effects t post (data (accPtr p xs 1)) (data (accPtr p xs 2)) rr mm

theorem only (three : xs.length = 3) (auth : Prepared s p xs e)
    (fr : Frame s t 192) (out : Saved t post p xs rr mm) :
    BankRegion.Only s post p xs Writes := by
  obtain ⟨one,two,_⟩ := MakerExitRequest.limits auth
  rw [row,BankTable.size] at one two
  intro x above outside
  refine (out.frame x ?_ ?_).trans (fr.keep x above)
  · rw [← one];exact outside 1 (by omega) (.inl rfl)
  · rw [← two];exact outside 2 (by omega) (.inr rfl)

theorem exactRows (out : Saved t post p xs rr mm)
    (exec : MakerExitRule.retire (row s p xs 1) (row s p xs 2) = some (rr,mm))
    (fields : MakerExitFields.Closed (row s p xs 1) (row s p xs 2) rr mm) :
    row post p xs 1 = rr ∧ row post p xs 2 = mm := by
  have left := BankWire.readback _ _ _ out.registration
  have right := BankWire.readback _ _ _ out.margin
  rw [fields.registration.2,row,BankTable.size] at left
  rw [fields.margin.2,row,BankTable.size] at right
  obtain ⟨_,_,_,_,_,rfl,rfl⟩ := MakerExitRule.decision.mp exec
  exact ⟨congrArg (fun bs => {row s p xs 1 with data := bs}) left,
    congrArg (fun bs => {row s p xs 2 with data := bs}) right⟩

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerExitRequest.Env) :=
  BankRetain.Preserved s post p xs len Writes ∧ MakerReadback.Balances s post p xs ∧
  MakerExitRequest.execute e (message s p xs len) (BankTable.records s p xs) =
    some (BankTable.records post p xs) ∧
  MakerExitFields.Closed (row s p xs 1) (row s p xs 2) (row post p xs 1) (row post p xs 2) ∧
  traceOf post = traceOf s

include h

theorem committed (ok : gate p len xs s = .ok () t)
    (exec : MakerExitRequest.execute e (message s p xs len)
      [row s p xs 0,row s p xs 1,row s p xs 2] = some [row s p xs 0,rr,mm])
    (fields : MakerExitFields.Closed (row s p xs 1) (row s p xs 2) rr mm)
    (out : Saved t post p xs rr mm) :
    Output s post p xs len e := by
  obtain ⟨three,orig,auth,fr⟩ := entered h ok
  have tab := table h orig
  have keep := BankRetain.preserve tab (only three auth fr out)
  have actor : row post p xs 0 = row s p xs 0 :=
    keep.sameRecord 0 (by omega) (by unfold Writes;decide)
  obtain ⟨reg,ma⟩ := exactRows out (MakerExitRequest.admission.mp exec).2.2 fields
  refine ⟨keep,?_,?_,?_,out.silent.trans fr.trace⟩
  · intro i hi
    have valid := orig i hi
    exact (BankOwnerNames.balance keep.serialized (BankTable.member hi) valid).trans
      (BankOwnerNames.balance tab.wire (BankTable.member hi) valid).symm
  · rw [rows three,rows three,actor,reg,ma]; exact exec
  · rw [reg,ma];exact fields

end Program.MakerExitReadback
