import FirmReplaceComplete

namespace Program.FirmReplaceBinding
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
open FirmReplaceComplete

theorem supplied (link : key book 10 = cap.account.key) (sz : book.data.length = 1750) :
    FirmRule.seeds book = FirmWriteRule.firmSeeds cap ++ [[byte book 9]] := by
  have size : ((book.data.drop 10).take 32).length = 32 := by
    simp only [List.length_take,List.length_drop]; omega
  obtain ⟨bound,eq⟩ := Output.recover ((book.data.drop 10).take 32)
  rw [size] at bound eq
  rw [FirmRule.seeds,FirmWriteRule.firmSeeds,← link,Governance.asBytes,key,BitVec.toNat_ofNat,
    Nat.mod_eq_of_lt (by exact bound),Wire.read,eq]
  rfl

include h

theorem bound (ok : FirmPublish.entry p s = .ok () post) :
    e.address (FirmWriteRule.firmSeeds (row s p xs 2) ++ [[byte (row s p xs 3) 9]]) =
      some (row s p xs 3).account.key ∧
    row post p xs 2 = row s p xs 2 ∧
    word (row post p xs 3) 122 = word (row post p xs 2) 158 := by
  have proof := complete h
  rw [ok,Receipt] at proof
  have four := proof.1.1
  have prep := proof.1.2.2.2.1
  have auth := prep.2.2.1
  have unchanged : row post p xs 2 = row s p xs 2 :=
    proof.2.1.sameRecord 2 (by omega) (by unfold FirmReplaceReadback.Writes;decide)
  rw [← supplied (cap := row s p xs 2) prep.2.2.2.1 (FirmRule.size auth),unchanged]
  exact ⟨(FirmGate.checked.mp auth).2.2.1,rfl,proof.2.2.2.2.1.epoch⟩

end Program.FirmReplaceBinding
