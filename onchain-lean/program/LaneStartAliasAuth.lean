import LaneStartReadOnly

namespace Program.LaneStartAliasAuth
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

open LaneStartReadOnly (protocol registration root marketStep capacity)
variable (room : 1160 < u.stackSp.toNat)
include wire many fixed fr room

theorem auth (hit : LaneStartLate.auth p len xs u = .ok () v) :
    (descriptor xs 9).isDup = false ∧ (descriptor xs 10).isDup = false ∧ Frame u v 464 := by
  simp only [LaneStartLate.auth,bind_ok_iff,OwnerContext.one] at hit
  obtain ⟨x,one,y,links,rest⟩ := hit
  have first := protocol (address wire many fixed fr (i:=2) (by decide) (by decide)) (by omega) one
  have after := later fr first
  simp only [LaneStartAccess.linked,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff] at links
  obtain ⟨_,⟨pm,rfl⟩,_,⟨cm,rfl⟩,_,⟨_,rfl⟩,_,rfl⟩ := links
  refine ⟨?_,?_,?_⟩
  · apply BankShape.original (BankDescriptor.valid wire (by omega))
    rw [← marker wire many fixed after (by decide) (by omega)]
    exact pm
  · apply BankShape.original (BankDescriptor.valid wire (by omega))
    rw [← marker wire many fixed after (by decide) (by omega)]
    exact cm
  · simp only [LaneStartAccess.identities,bind_ok_iff,OwnerContext.one,require_ok_iff,
      loadU8,rawLoadU8,SvmStep.ok.injEq,requireKeyEq_ok_iff] at rest
    obtain ⟨d,reg,z,ma,_,_,⟨_,rfl⟩,_,⟨_,rfl⟩,w,listing,_,bu,_,rfl⟩ := rest
    have second := registration (address wire many fixed after (i:=3) (by decide) (by decide))
      (by have := first.level;omega) reg
    have two := compose first second
    have third := root (address wire many fixed (later fr two) (i:=4) (by decide) (by decide))
      (by have := two.level;omega) ma
    have three := compose two third
    have fourth := marketStep (address wire many fixed (later fr three) (i:=5) (by decide) (by decide))
      (by have := three.level;omega) listing
    have four := compose three fourth
    have fifth := capacity (address wire many fixed (later fr four) (i:=6) (by decide) (by decide))
      (by have := four.level;omega) bu
    exact compose four fifth

end Program.LaneStartAliasAuth
