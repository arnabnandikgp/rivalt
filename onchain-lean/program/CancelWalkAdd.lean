import CancelWalkFlags

namespace Program.CancelWalkAdd
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book Ordered)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Located Mapped marks)
open PlacementCrossVisit (ordinal)
open PlacementCrossPosition (valid)
open PlacementPreview (sound)
open PlacementCrossFrame (pos)
open CancelHealth (exposed)
open CancelKeeperBalance (Balance)
open CollectSequence (bind refused)

variable {b : Book} {s t u : SvmState} {keys next : List Key} {xs ys : List Row}
    {cash i n k : Nat} {bad : Bool} {risk : Raw} {a : Ptr}
open CancelWalkFrame (Effect State)

open CancelWalkFlags (check disorder)
open CancelKeeperRow (add)

/-- Read the position and its matched risk row in the keeper frame.
The maintenance rate is at offset 179, separate from the initial rate. -/
theorem fields (h : State b s keys cash xs bad) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (cap : i < 16) (ok : Quote b i risk) (snap : BytesAt s a risk.data)
    (width : risk.data.length = 243) (low : 0x400000000 ≤ a.toNat) :
    CancelKeeperReads.Data s (b.ctx+160) (slot b.p i) a (CollectRates.row b.m risk i) := by
  apply CancelKeeperReads.fromRow _ snap width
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
    exact PlacementCrossPosition.price _ _ high
  · have init : (s.readU16 (a+177)).toNat = Wire.read risk.data 177 2 :=
      OwnerRead.read16 snap 177 (by omega)
    simp only [CollectRates.row,init,Int.toNat_natCast]


def record (ctx p j a : Ptr) : SolanaM Unit := do
  let seen ← add (ctx+160) p a ((← loadU64 ctx 80) != 0)
  storeU64 ctx 80 (if seen then 1 else 0)
  check ctx p j

def after (b : Book) (i : Nat) (keys : List Key) (cash : Nat) (xs : List Row)
    (bad : Bool) (risk : Raw) (t : SvmState) :=
  State b t keys cash (xs ++ [CollectRates.row b.m risk i]) (bad || disorder b i)

theorem checked (h : State b s keys cash xs bad) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (space : 48 ≤ s.stackSp.toNat) (prior : ∀ x ∈ xs, sound x = true) (len : xs.length < 16)
    (cap : i < 16) (ok : Quote b i risk) (im : BytesAt s a risk.data)
    (width : risk.data.length = 243) (low : 0x400000000 ≤ a.toNat) :
    FundSpec.Spec s (record b.ctx (slot b.p i) (ordinal i) a) (valid b i)
      (fun y => after b i keys cash xs bad risk y ∧ Effect b s y 48) := by
  have p := pos hi
  have below : s.stackSp.toNat ≤ (b.ctx+160).toNat := by have := h.site.view.lo;omega
  have data := fields h hi cap ok im width low
  by_cases leg : valid b i
  · have good : ∀ x ∈ CollectRates.row b.m risk i :: xs, sound x = true := by
      intro x mem
      rcases List.mem_cons.mp mem with rfl | prev
      · exact PlacementCrossPosition.sound ok leg
      · exact prior x prev
    obtain ⟨v,t,k,small,first,second,op,out⟩ := CancelKeeperAdd.passed data below space
      (by unfold PlacementArea.Space;omega) h.sums good (by rw [List.length_cons];omega)
    obtain ⟨before,fr⟩ := CancelWalkFrame.lookup h hi (CollectView.same first b.ctx)
      (CollectView.advance h.site.view first)
    obtain ⟨site,ord,frame⟩ := CancelWalkFlags.update before.site hi second before.order
    obtain ⟨post,written⟩ := CancelWalkFlags.seen site hi ord out
    obtain ⟨y,mark,result,last⟩ := CancelWalkFlags.checked post hi cap
    have step := ((fr.follow frame).follow written).follow last
    have effect : Effect b s y 48 := ⟨step.lower,by have := step.cost;omega,step.keep,step.trace⟩
    have done : record b.ctx (slot b.p i) (ordinal i) a s = .ok () y := by
      rw [record,bind (RouteRule.wordLoad ..),h.seen,bind op]
      exact mark
    exact (FundSpec.build (F:=fun y => after b i keys cash xs bad risk y ∧ Effect b s y 48)
      done ⟨result,effect⟩).map (by simp [leg]) (fun _ _ x => x)
  · have no : Portfolio.validLeg (CollectRates.row b.m risk i).leg = false :=
      Bool.eq_false_iff.mpr leg
    obtain ⟨u,k,_,_,op⟩ := CancelKeeperAdd.rejected (seen:=exposed xs) data below space no
    refine ⟨fun yes => (leg yes).elim,?_⟩
    intro u run
    rw [record,bind (RouteRule.wordLoad ..),h.seen,refused op] at run
    contradiction

end Program.CancelWalkAdd
