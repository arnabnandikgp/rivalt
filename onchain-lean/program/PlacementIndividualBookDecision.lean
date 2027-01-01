import PlacementIndividualBook

namespace Program.PlacementIndividualBookDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open CollectSequence (bind refused)
open PlacementIndividualBook (Input parent)
open RestingSlot (bit)

variable {s t : SvmState} {m r p prev held total : Ptr} {opening done : Bool}
    {i : Nat} {ma rec : Raw} {raw : Bytes}

def Fits (raw : Bytes) (prev held : Ptr) :=
  prev.toNat ≤ Wire.read raw 84 8 ∧ Wire.read raw 84 8 - prev.toNat + held.toNat < 2^64

def Space (raw : Bytes) (opening : Bool) := Wire.read raw 92 4 + bit opening < 2^32

def Admitted (ma rec : Raw) (raw : Bytes) (prev held : Ptr) (opening done : Bool) :=
  Fits raw prev held ∧ Space raw opening ∧ done = true ∧ PlaceOutcome.Available ma.data rec.data

variable (h : Input s m r i ma rec raw)
include h

theorem amounts :
    (∃ a n, PlacementSlotResult.Success s (slot m i) prev held total false opening a n) ↔
      Fits raw prev held ∧ Space raw opening := by
  simp only [PlacementSlotResult.Success,h.before,h.count,Fits,Space]
  constructor
  · rintro ⟨a,n,_,covers,sum,num,bound,_⟩
    have := a.toNat_lt
    exact ⟨⟨covers,by omega⟩,by omega⟩
  · rintro ⟨⟨covers,sum⟩,num⟩
    refine ⟨UInt64.ofNat (Wire.read raw 84 8 - prev.toNat + held.toNat),
      UInt64.ofNat (Wire.read raw 92 4 + bit opening),by simp,covers,?_,?_,?_,by simp⟩
    · rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt sum];omega
    · rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    · rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)];exact num

theorem admitted :
    (∃ t, PlacementPosting.book m r (slot m i) prev held total false opening done s = .ok () t) ↔
      Admitted ma rec raw prev held opening done := by
  rw [PlacementBooked.admitted h.inputs h.layout,amounts h]
  simp only [Admitted,PlaceOutcome.Available,parent,and_assoc]

theorem change (fits : Fits raw prev held) (space : Space raw opening) (total : Ptr) :
    ∃ u, PlacementSlot.change (slot m i) prev held total false opening s = .ok () u := by
  obtain ⟨a,n,ok⟩ := (amounts (total:=total) h).mpr ⟨fits,space⟩
  exact ⟨_,PlacementSlotResult.result.mpr ⟨a,n,ok,rfl⟩⟩

end Program.PlacementIndividualBookDecision
