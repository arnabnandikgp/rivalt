import LaneStartAliasCode

namespace Program.LaneStartAliasBook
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

open LaneStartSearch (bookStep bookFrame)
open LaneStartQuery (bookCheck confirm)
variable {q pid n disc r k ip b a : Ptr}

theorem header (ok : LaneStartAccess.published q pid n disc s = .ok () t) :
    s.mem q = ABI.nonDupMarker ∧ t = s := by
  simp only [LaneStartAccess.published,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,pure_ok_iff,AccountView.isWritable,AccountView.isExecutable,AccountView.dataLen,
    loadU8,rawLoadU8,loadU64,rawLoadU64,SvmStep.ok.injEq,require_ok_iff] at ok
  grind

theorem bookStepFrame (room : 96 ≤ s.stackSp.toNat)
    (hit : LaneStartAccess.bookBinding r k ip b s = .ok () t) :
    s.mem b = ABI.nonDupMarker ∧ Frame s t 96 := by
  rw [LaneStartPublication.bookParts] at hit
  obtain ⟨⟨⟩,w,head,step⟩ := (bind_ok_iff ..).mp hit
  obtain ⟨mark,eq⟩ := header head
  subst w
  rw [bookCheck] at step
  cases result : bookStep s r ip with
  | err c x => rw [result] at step;contradiction
  | ok rc x =>
    rw [result,confirm] at step
    split at step
    · rename_i yes
      simp only [LaneStartPublishedData.bookFields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
        loadU8,rawLoadU8,loadU32,rawLoadU32,SvmStep.ok.injEq,require_ok_iff] at step
      have eq : t = x := by grind
      have zero := beq_iff_eq.mp yes
      subst t rc
      exact ⟨mark,bookFrame room result⟩
    · contradiction

theorem both (room : 96 ≤ s.stackSp.toNat) (high : s.stackSp.toNat ≤ a.toNat)
    (hit : LaneStartPublication.check r k ip b a s = .ok () t) :
    s.mem b = ABI.nonDupMarker ∧ s.mem a = ABI.nonDupMarker := by
  rw [LaneStartPublication.check] at hit
  obtain ⟨⟨⟩,x,book,price⟩ := (bind_ok_iff ..).mp hit
  obtain ⟨mark,fr⟩ := bookStepFrame room book
  rw [LaneStartPublication.priceParts] at price
  obtain ⟨⟨⟩,_,head,_⟩ := (bind_ok_iff ..).mp price
  exact ⟨mark,(fr.keep a high).symm.trans (header head).1⟩

include wire many fixed fr

theorem moved (lots : Ptr) (ok : LaneStart.assign (data (budget p xs)) lots u = .ok () w) :
    w.stackSp = u.stackSp ∧ ∀ i, 9 ≤ i → i < xs.length →
      w.stackSp.toNat ≤ (accPtr p xs i).toNat ∧ w.mem (accPtr p xs i) = s.mem (accPtr p xs i) := by
  have slot := BankFundSpace.slot wire (i:=6) (by omega) (fixed _ (by decide))
  have off := slot.data
  have pad := slot.pad
  have endAt := (accPtr p xs (6+1)).toNat_lt
  let ptr := data (budget p xs)
  let rowB := {row s p xs 6 with data := BankWire.bytes u ptr 76}
  have im : BytesAt u ptr rowB.data :=
    BankWire.image (by unfold ptr data budget;omega)
  have bs : rowB.data.length = 76 := BankWire.length ..
  obtain ⟨_,out,level⟩ := LaneStartEconomics.budget im bs ok
  have size := LaneStartEconomics.size (lots:=lots) bs
  refine ⟨level,?_⟩
  intro i hi idx
  have sep := BankRegWindow.order wire (i:=6+1) (j:=i) (by omega) (by omega)
  have low := Nat.le_trans fr.stack (Nat.le_trans wire.low slot.low)
  refine ⟨by rw [level];omega,Eq.trans (out.frame _ ?_) (marker wire many fixed fr hi idx)⟩
  rw [size]
  unfold inSpanNat ptr data budget
  omega

end Program.LaneStartAliasBook
