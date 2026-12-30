import PlacementVisits
import PlaceOutcome

namespace Program.PlacementFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectMask (Tracked)
open PlaceStages (Inputs)
open AccountImage (KeyAt)
variable {s u : SvmState} {n r pid used mask p len m first q : Ptr}
    {ma rec : Raw} {xs : List Raw} {legacy owner : Key} {msg : Bytes}

def required (msg : Bytes) (rec : Raw) (legacy : Key) :=
  key rec 10 :: (if CrossApproval.revision msg = 0 then [legacy] else [])

/-- Flat packed controls with no other dynamic reads. The witness and
position searches use the original account order, even on replacement. -/
theorem packed (h : LegacyUse.Inputs s first n q pid 0 xs legacy owner [])
    (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (parent : BytesAt s m ma.data) (ml : ma.data.length = 1698)
    (data : BytesAt s r rec.data) (length : rec.data.length = 124)
    (witness : PageOrderRequest.witness p len m first n q pid 0 s = .ok used s)
    (take : PlacementExtras.consume first n r pid used s = .ok mask s)
    (exitAt : Inputs u m r ma.data rec.data) :
    (∃ t, PlaceExit.finish m r true (PlacementExtras.complete n mask) u = .ok () t) ↔
    (∀ a ∈ xs, a.account.key ∈ required msg rec legacy) ∧ PlaceOutcome.Available ma.data rec.data := by
  obtain ⟨_,ok,_⟩ := (PackedArguments.witness im size parent ml h).mp witness
  have before : Tracked used xs (if CrossApproval.revision msg = 0 then [legacy] else []) := by
    unfold PackedArguments.Allowed at ok
    split at ok
    · rename_i yes;rw [ite_eq_left yes];exact ok.2.2
    · rename_i no;rw [ite_eq_right no];exact ok
  have after := ((PlacementVisits.consume h.tab h.size h.bound h.distinct before data length
    h.program).mp take).2.1
  rw [PlaceOutcome.completeIff exitAt,PlacementVisits.complete h.size h.bound after]
  rfl

/-- One flat cross market with no other snapshot accounts. -/
theorem individual {margin record : Bytes} (exitAt : Inputs u m r margin record)
    (cap : n.toNat ≤ 64) :
    (∃ t, PlaceExit.finish m r false (PlacementExtras.complete n 0) u = .ok () t) ↔
      n = 0 ∧ PlaceOutcome.Available margin record := by
  rw [PlaceOutcome.completeIff exitAt]
  change (0 == CollectMask.mask n) = true ∧ _ ↔ _
  rw [beq_iff_eq,CollectMask.allBits _ _ cap]
  have eq : (∀ j, (0:Ptr).toNat.testBit j = true ↔ j < n.toNat) ↔ n = 0 := by
    constructor
    · intro none
      have zero := none 0
      simp at zero
      exact UInt64.toNat_inj.mp zero
    · rintro rfl;simp
  rw [eq]

end Program.PlacementFinish
