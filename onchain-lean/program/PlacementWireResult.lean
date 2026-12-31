import PlacementWireQuote

namespace Program.PlacementWireResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Layout)
open PlacementExposure (Reads)
open Portfolio (Row validLeg)
open GovernInput (Frame)
open CollectSequence (bind refused)
variable {s t : SvmState} {p slot a ix cash prior : Ptr} {x : Row} {msg snap : Bytes}
open PlacementWireQuote (amount)
open PlacementBudgetRead (output)
open OwnerScratch (keepInput)

/-- Assumes the risk reader's rate checks, raw row and snapshot field
bindings and space for transient allocations. The prior leg, preview,
direction and funded budget can all independently fail. -/
structure Input (s : SvmState) (slot a ix : Ptr) (msg snap : Bytes) (x : Row) : Prop where
  room : 192 ≤ s.stackSp.toNat
  data : Reads s (s.stackSp-96) slot a x
  rates : CollectRow.Rates x
  im : BytesAt s ix msg
  size : 152 ≤ msg.length
  above : s.stackSp.toNat ≤ ix.toNat
  snapshot : BytesAt s a snap
  width : snap.length = 243

theorem run (h : Input s slot a ix msg snap x) (cash prior : Ptr) :
    ∃ t k, 96 ≤ k ∧ k ≤ 192 ∧ Frame s t k ∧
      PlacementFlat.wire slot ix a cash prior s = output t (amount msg snap cash prior x) := by
  obtain ⟨u,k,lo,hi,fr,data,done⟩ := PlacementWireStart.start h.room h.data ix cash prior
  have level := fr.level
  have room := h.room
  have pos : (s.stackSp-96).toNat+96 = s.stackSp.toNat := by
    rw [u64_sub_toNat_noWrap (by change 96 ≤ s.stackSp.toNat;omega),show (96:Ptr).toNat = 96 by rfl]
    omega
  split at done
  · rename_i good
    have risk := h.data.area.riskLo
    have msg' := keepInput h.im h.above (GovernInput.below fr)
    have snap' := keepInput h.snapshot (by omega) (GovernInput.below fr)
    obtain ⟨t,out,eq⟩ := PlacementWireQuote.run data (by omega) (by omega)
      (PlacementPreview.soundIff.mpr ⟨good,h.rates⟩) msg' h.size snap' h.width cash prior
    have := out.level
    have := out.use
    refine ⟨t,s.stackSp.toNat-t.stackSp.toNat,by omega,by omega,
      ⟨by omega,fun j ge => (out.keep j (by omega)).trans (fr.keep j ge),
        out.quiet.trans fr.trace⟩,done.trans eq⟩
  · rename_i bad
    exact ⟨u,k,lo,by omega,fr,by rw [done,PlacementWireQuote.invalid bad,output]⟩

theorem quote (market : Wire.read msg 63 4 = x.market.toNat) (cash prior : Ptr) :
    PlacementCharge.quote msg cash.toNat prior.toNat [] [] x (PlaceShape.bit snap 213 != 0) =
      (amount msg snap cash prior x).map (fun n => (n-prior.toNat-PlacementCharge.fee msg,n)) := by
  rw [PlacementCharge.quote,ite_eq_right (fun h => h market)]
  unfold amount
  cases PlacementPreview.reserve cash.toNat 0 prior.toNat [] [] x (PlacementCharge.lots msg)
      (PlacementCharge.limit msg) (PlacementCharge.fee msg) (Wire.read msg 108 8)
      (PlaceShape.bit snap 213 != 0) (PlacementCharge.reduce msg) <;> rfl

end Program.PlacementWireResult
