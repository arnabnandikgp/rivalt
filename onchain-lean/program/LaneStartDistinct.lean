import LaneStartAliasBook

namespace Program.LaneStartDistinct
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartScope (Scope Away later together)
open MakerDynamic (data name)
open LaneStartWire (Find)
variable (wire : BankObserved.Input s p xs len) (many : 14 ≤ xs.length)
open LaneStartOriginal (Early marker address)
variable (fixed : Early xs) (fr : Scope s u p xs)

include wire many fixed fr

theorem unique (room : 1160 < u.stackSp.toNat) (aligned : u.stackSp.toNat % 8 = 0)
    (ok : late p len xs u = .ok () v) (done : complete p xs mb rb v = .ok () post) :
    BankOriginal.Unique xs := by
  obtain ⟨count,pm,cm,frame⟩ := LaneStartAliasCode.lateStep wire many fixed fr room aligned ok
  have step : loadU64 (ix p xs) 16 v = .ok (LaneStartFinish.count v p xs) v := rfl
  rw [complete,MakerClock.bind step] at done
  obtain ⟨⟨⟩,w,budget,after⟩ := (bind_ok_iff ..).mp done
  obtain ⟨⟨⟩,_,pub,_⟩ := (bind_ok_iff ..).mp after
  obtain ⟨depth,marker⟩ := LaneStartAliasBook.moved wire many fixed (later fr frame) _ budget
  have book := (marker 11 (by decide) (by omega)).2
  have price := marker 12 (by decide) (by omega)
  have enough : 96 ≤ w.stackSp.toNat := by rw [depth];have := frame.level;omega
  obtain ⟨bk,pr⟩ := LaneStartAliasBook.both enough price.1 pub
  have b := BankShape.original (BankDescriptor.valid wire (i:=11) (by omega)) (book.symm.trans bk)
  have c := BankShape.original (BankDescriptor.valid wire (i:=12) (by omega)) (price.2.symm.trans pr)
  intro i hi
  by_cases fst : i < 9 ∨ i = 13
  · exact fixed i fst
  rcases (by omega : i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12) with h|h|h|h <;> subst i
  · exact pm
  · exact cm
  · exact b
  · exact c

end Program.LaneStartDistinct
