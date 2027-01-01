import AdlPermitGuard

namespace Program.AdlPermitGeneration
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open TickLocationImage (locationBytes)
open GovernInput (Frame below keyAfter)
open CollectSequence (bind)
open GovernCheck (Spec)
open AdlPermitExposure
open Venue.Release (leg)
variable {s t u v : SvmState} {pid r m a p l : Ptr} {rec raw ip layout : Raw}
    {rt : Runtime} {n : Nat}
open AdlPermitGuard (Data Built)
open AdlPermitPageData (Witness pageWord)
variable {y : Venue.Tick.Location}

def verify (r m : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 r 81) == 1 && (← loadU8 m 0) == 1 &&
    (← loadU8 r 82) == (← loadU8 m 1) && (← loadU64 r 83) == (← loadU64 m 2) &&
    (← loadU8 r 91) == (← loadU8 m 10) && (← loadU64 r 92) == 1 &&
    (← loadU64 r 100) > 0) 6023

abbrev valid (rec : Raw) (y : Venue.Tick.Location) :=
  byte rec 81 = 1 ∧ byte rec 82 = y.side ∧ field rec 83 8 = Cross.enc 8 y.page ∧
  byte rec 91 = UInt8.ofNat y.offset ∧ word rec 92 = 1 ∧ 0 < word rec 100

theorem checked (h : BytesAt s r rec.data) (sz : 124 ≤ rec.data.length)
    (im : BytesAt s m (locationBytes y)) :
    verify r m s = .ok () t ↔ valid rec y ∧ t = s := by
  have tag : s.mem m = 1 := by
    have eq := im.data 0 (by rw [TickLocationImage.length];decide)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
    exact eq
  obtain ⟨one,two,off⟩ := TickPriorPage.read im
  simp only [SvmState.readU8] at one off
  have h81 : s.mem (r+81) = byte rec 81 := AccountImage.asByte h 81 (by omega)
  have h82 : s.mem (r+82) = byte rec 82 := AccountImage.asByte h 82 (by omega)
  have h91 : s.mem (r+91) = byte rec 91 := AccountImage.asByte h 91 (by omega)
  have h83 : s.readU64 (r+83) = word rec 83 := OwnerRead.wordAt h 83 (by omega)
  have h92 : s.readU64 (r+92) = word rec 92 := OwnerRead.wordAt h 92 (by omega)
  have h100 : s.readU64 (r+100) = word rec 100 := OwnerRead.wordAt h 100 (by omega)
  have pg := pageWord (raw:=rec) (i:=83) y.page (by omega)
  simp at pg
  simp [verify,bind_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU64,rawLoadU64,
    SvmState.readU8,one,two,off,tag,h81,h82,h91,h83,h92,h100,valid,pg,and_assoc]

def stamp (r m : Ptr) : SolanaM Unit := do
  storeU64 m 19 (← loadU64 r 100)

def after (s : SvmState) (r m : Ptr) := s.writeU64 (m+19) (s.readU64 (r+100))

theorem applied (s : SvmState) (r m : Ptr) : stamp r m s = .ok () (after s r m) := rfl

theorem recorded (h : Data s p l r ip layout rec) (out : Built s t ip layout)
    (room : 184 ≤ s.stackSp.toNat) :
    let m := s.stackSp-88
    Frame s (after t r m) 184 ∧ Witness (after t r m) r m rec (loc ip layout) (member ip) := by
  let m := s.stackSp-88
  let u := after t r m
  have low : m.toNat+88 = s.stackSp.toNat := TickBacking.stack s 88 (by omega)
  have level := out.frame.level
  have hi := s.stackSp.toNat_lt
  have m19 : (m+19).toNat = m.toNat+19 := u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have keep (j : Ptr) (apart : j.toNat < m.toNat+19 ∨ m.toNat+27 ≤ j.toNat) :
      u.mem j = t.mem j := by
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have fr : Frame s u 184 :=
    ⟨level,fun j hi => (keep j (by omega)).trans (out.frame.keep j hi),out.frame.trace⟩
  have same (i : Nat) (lo : 27 ≤ i) (fit : i ≤ 59) :
      WideMemory.value u (m+UInt64.ofNat i) = WideMemory.value t (m+UInt64.ofNat i) := by
    have pos : (m+UInt64.ofNat i).toNat = m.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega) (fun j _ _ => keep j (by omega))
  have locBytes : BytesAt u m (locationBytes (loc ip layout)) := by
    refine ⟨out.location.fits,?_⟩
    intro i lt
    have eq := out.location.data i lt
    rw [TickLocationImage.length] at lt
    have pos : (m+UInt64.ofNat i).toNat = m.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact (keep _ (by omega)).trans eq
  have recLen := h.recSize
  have im := h.later fr
  exact ⟨fr,im.recordData,im.recordAbove,im.recSize,locBytes,
    ⟨(same 27 (by decide) (by decide)).trans out.fields.qty,
      (same 43 (by decide) (by decide)).trans out.fields.weight,
      (same 59 (by decide) (by decide)).trans out.fields.cash⟩,
    out.limits,by change t.stackSp.toNat ≤ m.toNat;omega,by change m.toNat+83 ≤ _;omega,
    (SvmState.readU64_writeU64_same ..).trans (OwnerRead.wordAt (h.later out.frame).recordData 100 (by omega)),
    (Venue.Tick.splitTick _ _).1⟩

end Program.AdlPermitGeneration
