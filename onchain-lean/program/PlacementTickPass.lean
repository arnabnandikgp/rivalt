import PlacementTickEntry

namespace Program.PlacementTickPass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementTickEntry (Aligned)
open PlacementRequestRoute (prepare Retains)
open LaneCashLeg (inspect spent)
open PlacementBankTail (rest)
variable {w : SvmState}

def position (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  dataPtr (cursor p xs i)

def tick (p len : Ptr) (xs : List SerializedAccSpec) (i ctx : Ptr) :=
  let x := slots p xs len
  Tick.before ctx (dataPtr x.exec) (position p xs i) (dataPtr x.layout)

def Checked (s u v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i ctx : Ptr) (ip : Raw) :=
  let a := position p xs i
  Aligned (rows s p xs).exec (rows s p xs).layout ∧
  Portfolio.validLeg (Venue.Release.leg ip) = true ∧
  ∀ w, inspect a u = .ok () w → Frame u w (spent u a) ∧ tick p len xs i ctx w = .ok () v

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (chosen : Chosen s p xs e i ip)
    (facts : Inputs s t z u p len xs e mask i k b) (room : 1552 ≤ s.stackSp.toNat)
include h ready tail chosen facts room

theorem valid :
    GovernCheck.Spec u (inspect (position p xs i) u) (spent u (position p xs i))
      (Portfolio.validLeg (Venue.Release.leg ip) = true) := by
  have lev := facts.frame.level
  have cap := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  have pos := (PlacementChosen.located h ready tail facts.frame chosen).2
  exact PlacementTickEntry.leg pos.bytes chosen.2.2.2.2.2.1 (by omega) pos.above

theorem decision :
    prepare p len xs i ctx u = .ok () v ↔ Checked s u v p len xs i ctx ip := by
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have layout (y : SvmState) := PlacementTickEntry.layoutCheck (t:=y)
    (after im.exec facts.frame).bytes im.execSize (after im.layout facts.frame).bytes im.layoutSize
  have spec := valid h ready tail chosen facts room
  unfold prepare Checked
  rw [PlacementTickEntry.parts,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,head,rest⟩
    obtain ⟨aligned,rfl⟩ := (layout _).mp head
    rw [bind_ok_iff,OwnerContext.one] at rest
    obtain ⟨w,op,run⟩ := rest
    refine ⟨aligned,spec.iff.mp ⟨w,op⟩,?_⟩
    intro y pass
    unfold position at pass
    rw [op] at pass
    cases pass
    exact ⟨spec.frame w op,run⟩
  · rintro ⟨aligned,good,rest⟩
    obtain ⟨w,op⟩ := spec.iff.mpr good
    refine ⟨u,(layout _).mpr ⟨aligned,rfl⟩,?_⟩
    rw [bind_ok_iff,OwnerContext.one]
    exact ⟨w,op,(rest _ op).2⟩

theorem retains (tickKeeps : Aligned (rows s p xs).exec (rows s p xs).layout →
    Portfolio.validLeg (Venue.Release.leg ip) = true →
    ∀ w, inspect (position p xs i) u = .ok () w → Frame u w (spent u (position p xs i)) →
      ∀ v, tick p len xs i ctx w = .ok () v → ∃ n, Frame s v n) :
    Retains s u p len xs i ctx := by
  intro v op
  obtain ⟨alignment,leg,run⟩ := (decision h ready tail chosen facts room).mp op
  obtain ⟨w,inspected⟩ := (valid h ready tail chosen facts room).iff.mpr leg
  obtain ⟨fr,step⟩ := run w inspected
  exact tickKeeps alignment leg w inspected fr v step

end Program.PlacementTickPass
