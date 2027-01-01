import PlacementIndividualAliasBase
import PlacementCrossPosition

namespace Program.PlacementIndividualAliasPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasWindow (Window)
open CollectView (Effect)
open CollectRows (Book)
open PlacementCrossFrame (Frame)
open CollectSerialized (slot)
open Portfolio (Row)
open PlacementPreview (sound)
open PlacementAppend (Balance)
variable {b : Book} {ys : List Row} {risk : Raw} {target : Ptr}

open PlacementIndividualAliasBase (Base Rows high)
open PlacementCrossPosition (valid position cost price)

theorem checked (h : Base s t p xs len b m) (old : Rows t b i ys)
    (room : 48 ≤ t.stackSp.toNat) (cap : i < 16)
    (op : position (slot b.p i) t = .ok () u) :
    valid b i ∧ Base s u p xs len b (m+cost b i) ∧ Rows u b i ys ∧
    GovernInput.Frame t u (cost b i) := by
  let slotPtr := slot b.p i
  let value := t.readU64 (slotPtr+4)
  have lo := h.win.lo
  have hi := high h
  have spec := CollectPosition.serialized h.margin h.size i cap room
    (by have := h.above;omega)
  have size : (CollectLeg.size value).toNat = (RiskWire.readLeg b.m i).q.natAbs := by
    rw [← CollectLeg.decoded h.margin h.size i cap];exact (CollectLeg.quantity value).1
  have eq : CollectPosition.used (CollectLeg.size value) = cost b i := by
    simp only [CollectPosition.used,cost,← UInt64.toNat_inj,UInt64.toNat_zero,size,
      Int.natAbs_eq_zero]
  have same : position slotPtr t = Collect.position slotPtr (CollectLeg.size value) (CollectLeg.short value) t := by
    simp only [position,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,PlacementPortfolio.size,
      PlacementDraft.short,CollectLeg.size,CollectLeg.short,decide_eq_true_eq,value]
  have pass := same.symm.trans op
  have fr : GovernInput.Frame t u (CollectPosition.used (CollectLeg.size value)) := spec.frame u pass
  rw [eq] at fr
  have win := PlacementIndividualAliasWindow.advance h.win fr
  obtain ⟨later,now⟩ := PlacementIndividualAliasBase.lookup h old (CollectView.same fr _) win.view.prior
  exact ⟨spec.iff.mp ⟨_,pass⟩,later,now,fr⟩

theorem fields (h : Base s t p xs len b m) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (cap : i < 16) (ok : ActivateBounds.Valid risk) (snap : BytesAt t a risk.data)
    (width : risk.data.length = 243) (low : 0x400000000 ≤ a.toNat) :
    PlacementExposure.Reads t (b.ctx+160) (slot b.p i) a (CollectRates.row b.m risk i) := by
  have top := h.margin.fits
  have len := h.size
  have base := h.above
  have := snap.fits
  have := PlacementCrossFrame.pos hi
  have addr : (slot b.p i).toNat = b.p.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  refine ⟨⟨by omega,by omega,by omega,by omega⟩,⟨CollectLeg.decoded h.margin len i cap,
    FundSigned.decode snap 181 (by omega)⟩,?_,?_⟩
  · have eq : RiskWire.signed risk.data 135 16 = ActivateProof.pair (t.readU64 (a+135))
        (t.readU64 (a+143)) := ActivateBounds.signed snap 135 (by omega)
    have high := ((CollectRates.price _ _).mpr ⟨eq ▸ ok.1,eq ▸ ok.2.1⟩).2.2
    simp only [CollectContribution.price,CollectRates.row,eq]
    exact price _ _ high
  · have init : (t.readU16 (a+177)).toNat = Wire.read risk.data 177 2 :=
      OwnerRead.read16 snap 177 (by omega)
    simp only [CollectRates.row,init,Int.toNat_natCast]

end Program.PlacementIndividualAliasPosition
