import FirmReprice

namespace Program.FirmReadback
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmBank
variable (h : Context s p xs len e keys)
open FirmEntered

def Writes (i : Nat) := i = 1

theorem rows (two : xs.length = 2) :
    BankTable.records s p xs = [row s p xs 0,row s p xs 1] := by
  rw [BankTable.records,two];rfl

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (move : Bool) :=
  BankRetain.Preserved s post p xs len Writes ∧ MakerReadback.Balances s post p xs ∧
  execute e (arg s p xs len) (BankTable.records s p xs) move = some (BankTable.records post p xs) ∧
  FirmFields.Effect e (row s p xs 1) (row post p xs 1) (arg s p xs len) move ∧
  traceOf post = traceOf s

include h

theorem committed {k : Nat} (tag : Select s p len xs move) (yes : Accept s p xs len e keys move)
    (fr : Frame s u k) (write : FirmWrite.Done u post (acct p xs)
      (changed e (row s p xs 1) (arg s p xs len) move).data) :
    Output s post p xs len e move := by
  obtain ⟨two,orig,auth,live,fit⟩ := (FirmEntered.decision h).mp yes
  have tab := table h orig
  have size := FirmRule.size auth.1
  have same : (changed e (row s p xs 1) (arg s p xs len) move).data.length =
      (row s p xs 1).data.length := write.2.trans size.symm
  rw [row,BankTable.size] at same
  have only : BankRegion.Only s post p xs Writes := by
    intro x hi no
    exact (write.1.frame x (by rw [same];exact no 1 (by omega) rfl)).trans (fr.keep x hi)
  have keep := BankRetain.preserve tab only
  have who : row post p xs 0 = row s p xs 0 := keep.sameRecord 0 (by omega) (by unfold Writes;decide)
  have bs := BankWire.readback _ _ _ write.1.data
  rw [same] at bs
  have image : row post p xs 1 = changed e (row s p xs 1) (arg s p xs len) move :=
    congrArg (fun data => {row s p xs 1 with data := data}) bs
  refine ⟨keep,?_,?_,?_,write.1.quiet.trans fr.trace⟩
  · intro i hi
    have valid := orig i hi
    exact (BankOwnerNames.balance keep.serialized (BankTable.member hi) valid).trans
      (BankOwnerNames.balance tab.wire (BankTable.member hi) valid).symm
  · rw [rows two,rows two,who,image]
    exact FirmRule.decision.mpr ⟨tag.2,by rw [arg,message,BankWire.length];exact auth.2,
      auth.1,live,fit,rfl⟩
  · rw [image]
    cases move
    · exact FirmFields.revoked e _ size fit
    · exact FirmReprice.repriced size fit live

end Program.FirmReadback
