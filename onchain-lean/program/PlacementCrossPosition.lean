import PlacementCrossSnapshot

namespace Program.PlacementCrossPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book)
open PlacementCrossFrame (State Frame)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote)
variable {b : Book} {s t : SvmState} {keys : List Key} {xs : List Row}
    {flag : Bool} {risk : Raw} {a : Ptr} {i : Nat}

def position (p : Ptr) : SolanaM Unit := do
  let q ← loadU64 p 4
  Collect.position p (PlacementPortfolio.size q) (PlacementDraft.short q)

def valid (b : Book) (i : Nat) := Portfolio.validLeg (RiskWire.readLeg b.m i) = true

def cost (b : Book) (i : Nat) : Nat := if (RiskWire.readLeg b.m i).q = 0 then 0 else 48

theorem checked (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (space : 48 ≤ s.stackSp.toNat) (cap : i < 16) :
    FundSpec.Spec s (position (slot b.p i)) (valid b i)
      (fun t => State b t keys xs flag ∧ Frame b s t (cost b i)) := by
  let p := slot b.p i
  let q := s.readU64 (p+4)
  have lo := h.site.view.lo
  have spec := CollectPosition.serialized h.site.margin h.site.size i cap space
    (by have := h.site.above;omega)
  have size : (CollectLeg.size q).toNat = (RiskWire.readLeg b.m i).q.natAbs := by
    rw [← CollectLeg.decoded h.site.margin h.site.size i cap];exact (CollectLeg.quantity q).1
  have eq : CollectPosition.used (CollectLeg.size q) = cost b i := by
    simp only [CollectPosition.used,cost,← UInt64.toNat_inj,UInt64.toNat_zero,size,
      Int.natAbs_eq_zero]
  have same : position p s = Collect.position p (CollectLeg.size q) (CollectLeg.short q) s := by
    simp only [position,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,PlacementPortfolio.size,
      PlacementDraft.short,CollectLeg.size,CollectLeg.short,decide_eq_true_eq,q]
  refine ⟨fun ok => ?_,?_⟩
  · obtain ⟨t,pass⟩ := spec.iff.mpr ok
    exact ⟨t,same.trans pass⟩
  · intro t op
    have pass := same.symm.trans op
    have fr : GovernInput.Frame s t (CollectPosition.used (CollectLeg.size q)) := spec.frame t pass
    rw [eq] at fr
    have eff := CollectView.same fr b.ctx
    exact ⟨spec.iff.mp ⟨_,pass⟩,PlacementCrossFrame.lookup h hi eff (CollectView.advance h.site.view fr),
      Frame.lookup eff⟩

theorem price (lo hi : Ptr) (zero : hi = 0) :
    lo.toNat = (ActivateProof.pair lo hi * Portfolio.quantum).toNat / 1000000 := by
  simp only [zero,ActivateProof.pair,UInt64.toNat_zero,Portfolio.quantum]
  split <;> omega

theorem fields (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (cap : i < 16) (ok : Quote b i risk) (snap : BytesAt s a risk.data)
    (width : risk.data.length = 243) (low : 0x400000000 ≤ a.toNat) :
    PlacementExposure.Reads s (b.ctx+160) (slot b.p i) a (CollectRates.row b.m risk i) := by
  have top := h.site.margin.fits
  have len := h.site.size
  have base := h.site.above
  have := snap.fits
  have := PlacementCrossFrame.pos hi
  have addr : (slot b.p i).toNat = b.p.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  refine ⟨⟨by omega,by omega,by omega,by omega⟩,⟨CollectLeg.decoded h.site.margin len i cap,
    FundSigned.decode snap 181 (by omega)⟩,?_,?_⟩
  · have eq : RiskWire.signed risk.data 135 16 = ActivateProof.pair (s.readU64 (a+135))
        (s.readU64 (a+143)) := ActivateBounds.signed snap 135 (by omega)
    have high := ((CollectRates.price _ _).mpr ⟨eq ▸ ok.valid.1,eq ▸ ok.valid.2.1⟩).2.2
    simp only [CollectContribution.price,CollectRates.row,eq]
    exact price _ _ high
  · have init : (s.readU16 (a+177)).toNat = Wire.read risk.data 177 2 :=
      OwnerRead.read16 snap 177 (by omega)
    simp only [CollectRates.row,init,Int.toNat_natCast]

theorem sound (ok : Quote b i risk) (leg : valid b i) :
    PlacementPreview.sound (CollectRates.row b.m risk i) = true :=
  PlacementPreview.soundIff.mpr ⟨leg,(CollectRates.valid b.m risk i).mp ok.valid⟩

end Program.PlacementCrossPosition
