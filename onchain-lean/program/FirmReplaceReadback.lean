import FirmReplaceInput

namespace Program.FirmReplaceReadback
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmReplaceRoute
open FirmWriteRule (records registered publish)
open FirmReplaceBank
variable (h : Context s p xs len e keys)
open FirmReplaceAccess FirmReplaceInput

def Writes (i : Nat) := i = 3

theorem rows (four : xs.length = 4) :
    BankTable.records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3] := by
  rw [BankTable.records,four];rfl

abbrev result (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : FirmRule.Env) :=
  FirmReplace.replace e (row s p xs 3) (body s p xs len) (expected s p xs len) (depth s p xs)

def Accept (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : FirmRule.Env) (keys : Nat → Key) :=
  xs.length = 4 ∧ BankAlias.Distinct keys xs.length ∧ Select s p len xs ∧
    Prepared s p xs len e ∧ result s p xs len e ≠ none

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : FirmRule.Env) :=
  BankRetain.Preserved s post p xs len Writes ∧ MakerReadback.Balances s post p xs ∧
  publish e (message s p xs len) (BankTable.records s p xs) = some (BankTable.records post p xs) ∧
  FirmInstalled.Installed (row s p xs 3) (row post p xs 3) (body s p xs len) (depth s p xs) ∧
  traceOf post = traceOf s

include h

theorem decision :
    Accept s p xs len e keys ↔ xs.length = 4 ∧ BankOriginal.Unique xs ∧ Select s p len xs ∧
      Prepared s p xs len e ∧ result s p xs len e ≠ none := by
  rw [Accept,BankAlias.distinct h.serial]

theorem committed (tag : Select s p len xs) (ok : gate p len xs s = .ok () t)
    (fr : Frame s (MakerClock.stamp t) 344) (done : result s p xs len e = some out)
    (effect : FirmInstalled.Installed (row s p xs 3) out (body s p xs len) (depth s p xs))
    (write : FundChunk.Chunk (MakerClock.stamp t) post (acct p xs) 1750 out.data) :
    Output s post p xs len e := by
  obtain ⟨four,orig,auth,_⟩ := entered h ok
  have tab := table h orig
  have sz := FirmRule.size auth.2.2.1
  have same := write.len.trans sz.symm
  rw [row,BankTable.size] at same
  have only : BankRegion.Only s post p xs Writes := by
    intro x hi no
    exact (write.write.frame x (by rw [same];exact no 3 (by omega) rfl)).trans (fr.keep x hi)
  have keep := BankRetain.preserve tab only
  have who : row post p xs 0 = row s p xs 0 := keep.sameRecord 0 (by omega) (by unfold Writes;decide)
  have ra : row post p xs 1 = row s p xs 1 := keep.sameRecord 1 (by omega) (by unfold Writes;decide)
  have ca : row post p xs 2 = row s p xs 2 := keep.sameRecord 2 (by omega) (by unfold Writes;decide)
  have bs := BankWire.readback _ _ _ write.write.data
  rw [same] at bs
  have image : row post p xs 3 = out := by
    have read : row post p xs 3 = {row s p xs 3 with data := out.data} :=
      congrArg (fun data => {row s p xs 3 with data := data}) bs
    obtain ⟨_,_,_,_,_,rfl⟩ := FirmReplace.decision.mp done
    exact read
  refine ⟨keep,?_,?_,by rw [image];exact effect,write.write.quiet.trans fr.trace⟩
  · intro i hi
    have valid := orig i hi
    exact (BankOwnerNames.balance keep.serialized (BankTable.member hi) valid).trans
      (BankOwnerNames.balance tab.wire (BankTable.member hi) valid).symm
  · rw [rows four,rows four,who,ra,ca,image]
    simp only [publish,guard]
    obtain ⟨recordsOk,registeredOk,authorizedOk,lane,owner,wide⟩ := auth
    have width : 16 ≤ (message s p xs len).length := by rw [message,length];exact wide
    unfold result body expected depth at done
    simp [tag.2,width,recordsOk,registeredOk,authorizedOk,lane,owner,done]

end Program.FirmReplaceReadback
