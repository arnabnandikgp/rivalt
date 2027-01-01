import LaneStartOriginal

namespace Program.LaneStartReadOnly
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

open LaneStartOriginal (header writable)
variable {q pid size disc o m k r z : Ptr} {key : Key}

theorem protocol (im : Address.Stored s (name q) key) (room : 72 ≤ s.stackSp.toNat)
    (hit : FirmEnroll.protocol o q pid s = .ok () t) : Frame s t 72 := by
  rw [FirmEnrollProtocol.parts] at hit
  obtain ⟨⟨⟩,x,one,tail⟩ := (bind_ok_iff ..).mp hit
  have eq : t = x := by
    unfold FirmEnrollProtocol.check at tail
    simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff] at tail
    grind
  subst t
  exact (FirmEnrollProtocol.derived im room).frame _ one

theorem registration (im : Address.Stored s (name r) key) (room : 88 ≤ s.stackSp.toNat)
    (hit : LaneEndAccess.registration o r m pid s = .ok () t) : Frame s t 88 := by
  rw [LaneEndLinks.regParts] at hit
  simp only [bind_ok_iff,OwnerContext.one] at hit
  obtain ⟨_,head,x,one,tail⟩ := hit
  obtain ⟨_,rfl⟩ := header head
  have eq : t = x := by
    unfold MakerExitHeader.checkReg at tail
    simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff] at tail
    grind
  subst t
  exact (MakerExitLookup.regLookup im room).frame _ one

theorem root (im : Address.Stored s (name m) key) (room : 104 ≤ s.stackSp.toNat)
    (hit : MakerExit.margin o r m pid s = .ok () t) : Frame s t 104 := by
  rw [MakerExitHeader.marginParts] at hit
  simp only [bind_ok_iff,OwnerContext.one] at hit
  obtain ⟨_,head,x,one,tail⟩ := hit
  obtain ⟨_,rfl,_⟩ := writable head
  have eq : t = x := by
    unfold MakerExitHeader.checkMargin at tail
    simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,loadU32,rawLoadU32,Owner.check,SvmStep.ok.injEq,require_ok_iff] at tail
    grind
  subst t
  exact (MakerExitLookup.marginLookup im room).frame _ one

theorem marketStep (im : Address.Stored s (name k) key) (room : 88 ≤ s.stackSp.toNat)
    (hit : LaneStartAccess.marketBinding k m pid s = .ok () t) : Frame s t 88 := by
  rw [LaneStartMarket.parts] at hit
  obtain ⟨⟨⟩,x,one,tail⟩ := (bind_ok_iff ..).mp hit
  have eq : t = x := by
    unfold LaneStartMarket.fields at tail
    simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff] at tail
    grind
  subst t
  exact (LaneStartMarket.derived im room).frame _ one

theorem capacity (im : Address.Stored s (name z) key) (room : 112 ≤ s.stackSp.toNat)
    (hit : LaneEndAccess.budget z k pid s = .ok () t) : Frame s t 112 := by
  rw [LaneEndLinks.budgetParts] at hit
  simp only [bind_ok_iff,OwnerContext.one] at hit
  obtain ⟨_,head,x,one,tail⟩ := hit
  obtain ⟨_,rfl,_⟩ := writable head
  have eq : t = x := by
    unfold LaneEndLinks.checkBudget at tail
    simp only [bind_ok_iff,
      loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff] at tail
    grind
  subst t
  exact (LaneEndAddresses.budgetLookup im room).frame _ one

end Program.LaneStartReadOnly
