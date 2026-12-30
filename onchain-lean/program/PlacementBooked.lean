import PlacementRecord

namespace Program.PlacementBooked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceStages (Inputs)
open PlaceOutcome (Updated Available Expected attempted)
open PlacementSlotResult (store)
open CollectSequence (bind)
open FundChunk (Chunk)
variable {s u t : SvmState} {m r p previous held total : Ptr} {ma rec : Bytes}
    {packed opening complete : Bool}

structure Layout (m r p : Ptr) (ma rec : Bytes) : Prop where
  fits : p.toNat+96 ≤ 2^64
  afterMa : m.toNat+ma.length ≤ p.toNat
  apart : p.toNat+96 ≤ r.toNat ∨ r.toNat+rec.length ≤ p.toNat

theorem retained {q : Ptr} {xs : Bytes} (h : FundBuffer.Source s q xs)
    (fit : p.toNat+96 ≤ 2^64)
    (away : p.toNat+96 ≤ q.toNat ∨ q.toNat+xs.length ≤ p.toNat)
    (slot : PlacementSlot.change p previous held total packed opening s = .ok () u) :
    FundBuffer.Source u q xs := by
  have frame := (PlacementSlotResult.stored fit slot).2.2.2.2
  have level : u.stackSp = s.stackSp := by
    obtain ⟨_,_,_,rfl⟩ := PlacementSlotResult.result.mp slot
    rfl
  refine ⟨⟨h.image.fits,?_⟩,level ▸ h.above⟩
  intro i lt
  have yes := h.image.fits
  have off : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [frame _ (by omega),h.image.data]

theorem continued (input : Inputs s m r ma rec) (loc : Layout m r p ma rec)
    (slot : PlacementSlot.change p previous held total packed opening s = .ok () u) :
    Inputs u m r ma rec := by
  refine ⟨retained input.ma loc.fits (.inr loc.afterMa) slot,
    retained input.recBytes loc.fits loc.apart slot,input.maWidth,input.recWidth,input.apart,?_⟩
  obtain ⟨_,_,_,rfl⟩ := PlacementSlotResult.result.mp slot
  exact input.room

def Last (u t : SvmState) (m r p total : Ptr) (packed : Bool) :=
  if packed then Chunk u t (r+81) 27 (PlacementRecord.flag u p :: List.replicate 26 0)
  else Chunk u t (m+91) 8 (encode 8 total.toNat)

theorem outcome (input : Inputs s m r ma rec) (loc : Layout m r p ma rec)
    (slot : PlacementSlot.change p previous held total packed opening s = .ok () u)
    (complete : Bool) :
    let op := PlacementPosting.book m r p previous held total packed opening complete s
    match Expected packed complete ma rec with
    | none => ∃ v t, op = .ok () t ∧ Updated u v m r packed ma rec ∧ Last v t m r p total packed
    | some code => ∃ t, op = .err code t ∧ OwnerReceipt.visible s op = s ∧
        traceOf t = traceOf (OwnerTriple.logged s (attempted packed rec)) := by
  have result := PlaceOutcome.run (continued input loc slot) packed complete
  dsimp only
  rw [PlacementPosting.book,bind slot]
  cases h : Expected packed complete ma rec with
  | none =>
    rw [h] at result
    obtain ⟨v,run,changed⟩ := result
    rw [bind run]
    cases packed
    · have size := input.ma.image.fits
      have width := input.maWidth
      have off : (m+91).toNat = m.toNat+91 := u64_add_ofNat_toNat_noWrap (k := 91) (by omega)
      exact ⟨v,_,rfl,changed,FundChunk.word v (m+91) total (by omega)⟩
    · have size := input.recBytes.image.fits
      have width := input.recWidth
      obtain ⟨t,op,chunk⟩ := PlacementRecord.result (s := v) (p := p) (r := r) (by omega)
      exact ⟨v,t,op,changed,chunk⟩
  | some code =>
    rw [h] at result
    obtain ⟨t,run,log,_⟩ := result
    simp only [Bind.bind,SolanaM.bind,run]
    refine ⟨t,rfl,rfl,log.trans ?_⟩
    obtain ⟨_,_,_,rfl⟩ := PlacementSlotResult.result.mp slot
    rfl

/-- No slot success premise here. Failure to fit the counters, a mismatch
in the isolated total, unused accounts or exhausted exit counters each
exclude success. Source images cover the margin prefix and record. -/
theorem admitted (input : Inputs s m r ma rec) (loc : Layout m r p ma rec) :
    (∃ t, PlacementPosting.book m r p previous held total packed opening complete s = .ok () t) ↔
    (∃ a n, PlacementSlotResult.Success s p previous held total packed opening a n) ∧
      complete = true ∧ Available ma rec := by
  constructor
  · rintro ⟨t,h⟩
    rw [PlacementPosting.book,bind_ok_iff,OwnerContext.one] at h
    obtain ⟨v,slot,h⟩ := h
    rw [bind_ok_iff] at h
    obtain ⟨⟨⟩,w,finish,_⟩ := h
    obtain ⟨a,n,ok,_⟩ := PlacementSlotResult.result.mp slot
    exact ⟨⟨a,n,ok⟩,(PlaceOutcome.completeIff (continued input loc slot)).mp ⟨w,finish⟩⟩
  · rintro ⟨⟨a,n,ok⟩,rfl,room⟩
    have slot := PlacementSlotResult.result.mpr ⟨a,n,ok,(rfl : store s p a n = _)⟩
    have steps := outcome input loc slot true
    have none : Expected packed true ma rec = none := by
      unfold Available at room
      simp [Expected,room.1,room.2.1,room.2.2,Nat.not_le.mpr room.1]
    rw [none] at steps
    obtain ⟨_,t,yes,_⟩ := steps
    exact ⟨t,yes⟩

end Program.PlacementBooked
