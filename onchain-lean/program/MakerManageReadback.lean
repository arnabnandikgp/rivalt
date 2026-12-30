import MakerManageInput
import MakerReadback

namespace Program.MakerManageReadback
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule
open MakerManageRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open MakerManageBank
variable (h : Context s p xs len e keys)
open MakerManageAccess (entered)
open MakerClock (stamp)
open MakerManageInput

open MakerReadback (Writes Balances balances)
open MakerSigned (rows)
open MakerManageFields (Image)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) :=
  BankRetain.Preserved s post p xs len Writes ∧ Balances s post p xs ∧
  execute e (arg s p xs len) (BankTable.records s p xs) =
    some (BankTable.records post p xs,[configured (row s p xs 2) (arg s p xs len)]) ∧
  Image (row s p xs 2) (arg s p xs len) (row post p xs 2) ∧
  MakerShape.Valid (row post p xs 2).data 190 ∧
  Wire.read (row post p xs 2).data 182 8 = Wire.read (row s p xs 2).data 182 8+1 ∧
  traceOf post = traceOf (OwnerTriple.logged s [configured (row s p xs 2) (arg s p xs len)])

include h

theorem committed (yes : Accept s p xs len e keys) (ok : gate p len xs s = .ok () t)
    (out : MakerManageWrite.Result (stamp t) post (accPtr p xs 2) (row s p xs 2)
      (arg s p xs len)) : Output s post p xs len e := by
  obtain ⟨three,orig,tag,auth,live⟩ := (MakerManageInput.decision h).mp yes
  have fr := clock h ok
  have tab := table h orig
  have sz := MakerManageRule.size auth.1
  have width := (ready h ok).width
  have fields := MakerManageFields.fields sz width
  have only : BankRegion.Only s post p xs Writes := by
    intro j hi no
    refine (out.keep j (by have := fr.level;omega) ?_).trans (fr.keep j hi)
    rw [row,BankTable.size]
    exact no 2 (by omega) rfl
  have keep := BankRetain.preserve tab only
  have who : row post p xs 0 = row s p xs 0 := keep.sameRecord 0 (by omega) (by unfold MakerReadback.Writes;decide)
  have ctrl : row post p xs 1 = row s p xs 1 := keep.sameRecord 1 (by omega) (by unfold MakerReadback.Writes;decide)
  have bs := BankWire.readback _ _ _ out.image
  rw [fields.size,row,BankTable.size] at bs
  have eq : row post p xs 2 = changed (row s p xs 2) (arg s p xs len) :=
    congrArg (fun data => {row s p xs 2 with data := data}) bs
  refine ⟨keep,balances tab keep,?_,?_,?_,?_,out.eventLog.trans (OwnerEmit.loggedTrace _ fr.trace)⟩
  · rw [rows three,rows three,who,ctrl,eq]
    exact MakerManageRule.decision.mpr ⟨tag.2,width,auth.1,live,rfl,rfl⟩
  · rw [eq];exact fields
  · rw [eq];exact MakerManageFields.checked fields sz live
  · rw [eq];exact MakerManageFields.generation fields live

end Program.MakerManageReadback
