import PlacementIndividualBookDecision

namespace Program.PlacementIndividualBookRefusal
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open CollectSequence (bind refused)
open PlacementIndividualBook (Input parent)
open PlacementIndividualBookDecision (Fits Space Admitted change)
open RestingSlot (bit)

variable {s t : SvmState} {m r p prev held total before : Ptr} {opening done : Bool}
    {i : Nat} {ma rec : Raw} {raw : Bytes} {n : UInt32}

theorem insufficient (no : ¬(prev.toNat ≤ before.toNat ∧
    before.toNat - prev.toNat + held.toNat < 2^64)) :
    RestingCalc.move before prev held 6013 s = .err 6013 s := by
  rw [RestingCalc.move]
  by_cases h : prev ≤ before
  · have fit : ¬ held ≤ 0xffffffffffffffff - (before-prev) := by
      intro yes
      have le := UInt64.le_iff_toNat_le.mp h
      have covers := PackedWalk.fits.mp yes
      rw [u64_sub_toNat_noWrap le] at covers
      exact no ⟨le,covers⟩
    simp only [decide_eq_true h,decide_eq_false fit]
    rfl
  · rw [decide_eq_false h];rfl

theorem overflow (no : ¬ n.toNat + bit opening < 2^32) :
    RestingCalc.count n opening false s = .err 6010 s := by
  have bound := n.toNat_lt
  cases opening
  · exact (no bound).elim
  · have max : n = 0xffffffff := UInt32.toNat_inj.mp (by
      change n.toNat = 4294967295
      change ¬ n.toNat + 1 < 2^32 at no
      omega)
    rw [max]
    rfl

variable (h : Input s m r i ma rec raw)
include h

theorem early (notFit : ¬(Fits raw prev held ∧ Space raw opening)) (total : Ptr) :
    PlacementSlot.change (slot m i) prev held total false opening s =
      .err (if prev.toNat ≤ Wire.read raw 84 8 ∧ Wire.read raw 84 8 - prev.toNat + held.toNat < 2^64
        then 6010 else 6013) s := by
  let p := slot m i
  rw [PlacementSlot.change,bind (RouteRule.intLoad ..),bind
    (show RestingCalc.capacity false opening (s.readU32 (p+92)) s = .ok () s by rfl),
    bind (RouteRule.wordLoad ..)]
  by_cases yes : prev.toNat ≤ Wire.read raw 84 8 ∧ Wire.read raw 84 8 - prev.toNat + held.toNat < 2^64
  · rw [ite_eq_left yes]
    have fit : Fits raw prev held := yes
    obtain ⟨a,paid⟩ := (RestingSlot.possible (s:=s) (before:=s.readU64 (p+84)) (old:=prev)
      (held:=held) (code:=6013)).mpr (by rw [h.before];exact yes)
    rw [bind paid,refused (overflow (by
      rw [h.count];exact fun ok => notFit ⟨fit,ok⟩))]
  · rw [ite_eq_right yes,refused (insufficient (by rw [h.before];exact yes))]

/-- Slot funding is checked before the opening count. Unused witnesses
are checked before the three sequence counters. -/
def reason (raw : Bytes) (prev held : Ptr) (opening done : Bool) : Ptr :=
  if prev.toNat ≤ Wire.read raw 84 8 ∧ Wire.read raw 84 8 - prev.toNat + held.toNat < 2^64 then
    if Wire.read raw 92 4 + bit opening < 2^32 then
      if done then 6010 else 6028
    else 6010
  else 6013

theorem rejection (no : ¬ Admitted ma rec raw prev held opening done) (total : Ptr) :
    let op := PlacementPosting.book m r (slot m i) prev held total false opening done s
    ∃ t, op = .err (reason raw prev held opening done) t ∧
      OwnerReceipt.visible s op = s ∧ traceOf t = traceOf s := by
  dsimp only
  by_cases both : Fits raw prev held ∧ Space raw opening
  · obtain ⟨u,step⟩ := change h both.1 both.2 total
    have out := PlacementBooked.outcome h.inputs h.layout step done
    have code : PlaceOutcome.Expected false done (ma.data.take 150) rec.data =
        some (reason raw prev held opening done) := by
      have fault : ¬(done = true ∧ PlaceOutcome.Available ma.data rec.data) :=
        fun yes => no ⟨both.1,both.2,yes⟩
      unfold Fits Space at both
      unfold PlaceOutcome.Available at fault
      cases done <;> simp [PlaceOutcome.Expected,parent,reason,both.1,both.2] at fault ⊢
      exact fault
    rw [code] at out
    obtain ⟨t,op,rollback,quiet⟩ := out
    have empty : PlaceOutcome.attempted false rec.data = [] := rfl
    rw [empty,OwnerTriple.noneLogged] at quiet
    exact ⟨t,op,rollback,quiet⟩
  · have fails := early h both total
    have code : (if prev.toNat ≤ Wire.read raw 84 8 ∧
        Wire.read raw 84 8 - prev.toNat + held.toNat < 2^64 then (6010 : Ptr) else 6013) =
        reason raw prev held opening done := by
      unfold reason
      split
      · rename_i fit
        exact (ite_eq_right (fun ok => both ⟨fit,ok⟩)).symm
      · rfl
    rw [code] at fails
    rw [PlacementPosting.book,refused fails]
    exact ⟨s,rfl,rfl,rfl⟩

end Program.PlacementIndividualBookRefusal
