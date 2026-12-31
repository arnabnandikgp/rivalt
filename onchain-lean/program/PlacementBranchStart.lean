import PlacementBankStep

namespace Program.PlacementBranchStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open PlacementBankInput (slots rows)
open PlacementRoute (headers commit)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {b : Bool}
open PlaceShape (Format revision)
open PackedBytes (atOffset)

def endArgs (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  atOffset (OwnerPair.message p xs) (revision (BankWire.message s p xs len))

theorem decode (h : BankObserved.Input s p xs len)
    (fmt : Format (BankWire.message s p xs len) b) {used : Nat} (fr : Frame s t used) :
    PlaceWire.decode (OwnerPair.message p xs) len b t = .ok (endArgs s p xs len) t := by
  obtain ⟨hi,image,_⟩ := BankLayout.instruction h.wire h.low
  have later := OwnerScratch.keepInput image hi (below fr)
  exact (PlaceDecode.complete later (BankWire.length ..).symm).mpr ⟨fmt,rfl,rfl⟩

def buffer (s : SvmState) := s.stackSp-40
def prepared (s : SvmState) := {s with stackSp := buffer s}

theorem allocated (s : SvmState) :
    stackAlloc 40 s = .ok (buffer s) (prepared s) := rfl

theorem frame (room : 40 ≤ s.stackSp.toNat) : Frame s (prepared s) 40 := by
  have top : (buffer s).toNat+40 = s.stackSp.toNat := by
    rw [buffer,u64_sub_toNat_noWrap (by exact room),show (40:Ptr).toNat = 40 by rfl];omega
  exact ⟨top,fun _ _ => rfl,rfl⟩

end Program.PlacementBranchStart
