import DefaultPendingIndexed

namespace Program.DefaultPendingMembership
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
open AdlPermitGuard (Data Approved)
open AdlPermitPageData (Page)
variable {rest : List Row} {count : Ptr}

abbrev offPage (ip rec : Raw) :=
  (byte rec 81 = 2 ∧ word rec 92 = 0 ∧ word rec 100 = 0) ∨
  (byte rec 81 = 0 ∧ (leg ip).q = 0)

theorem path (h : Data s p l r ip layout rec) :
    DefaultPendingWitness.membership pid a count p l r s = .ok () t ↔
    aligned rec layout ∧ ((offPage ip rec ∧ count = 0 ∧ t = s) ∨
      (byte rec 81 ≠ 2 ∧ (leg ip).q ≠ 0 ∧ count = 1 ∧
        DefaultPendingWitness.indexed pid a p l r s = .ok () t)) := by
  have sz := h.recSize
  have width := h.idxLen
  have len := h.srcLen
  have shard : s.readU16 (r+79) < s.readU16 (l+54) ↔ aligned rec layout := by
    rw [UInt16.lt_iff_toNat_lt]
    have f : (s.readU16 (r+79)).toNat = Wire.read rec.data 79 2 := OwnerRead.read16 h.recordData 79 (by omega)
    have g : (s.readU16 (l+54)).toNat = Wire.read layout.data 54 2 := OwnerRead.read16 h.index 54 (by omega)
    rw [f,g]
  have tag : s.readU8 (r+81) = byte rec 81 := AccountImage.asByte h.recordData 81 (by omega)
  have flat : (s.readU64 (p+57) == 0) = true ↔ (leg ip).q = 0 := by
    have pos := (LaneCashMemberWords.qty (AdlPermitPrefix.cut ip 157)
      (AdlPermitPrefix.length len) (AdlPermitPrefix.bytes h.src 157)).1
    rw [AdlPermitPrefix.position] at pos
    rw [TickMemberImage.zero,pos]
  have gen : WideMemory.value s (r+92) = 0 ↔ word rec 92 = 0 ∧ word rec 100 = 0 := by
    have f : s.readU64 (r+92) = word rec 92 := OwnerRead.wordAt h.recordData 92 (by omega)
    have g : s.readU64 (r+100) = word rec 100 := OwnerRead.wordAt h.recordData 100 (by omega)
    rw [WideMemory.value,UInt64.add_assoc,show (92:Ptr)+8 = 100 by rfl,f,g]
    simp [WideValue.join,← UInt64.toNat_inj];omega
  rw [DefaultPendingWitness.membership,bind (show loadU16 r 79 s = .ok (s.readU16 (r+79)) s by rfl),
    bind (show loadU16 l 54 s = .ok (s.readU16 (l+54)) s by rfl),bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,decide_eq_true_eq,shard]
  have rest (x : SvmState) (eq : x = s) : loadU8 r 81 x = .ok (byte rec 81) s := by
    subst x;rw [←tag];rfl
  simp only [and_assoc,exists_and_left,exists_eq_left,bind (rest s rfl)]
  by_cases kind : byte rec 81 = 2
  · rw [ite_eq_left (beq_iff_eq.mpr kind),bind (WideOperation.zero ..)]
    simp [bind_ok_iff,require_ok_iff,offPage,kind,gen,and_assoc]
  · rw [ite_eq_right (mt beq_iff_eq.mp kind)]
    rw [bind (RouteRule.wordLoad ..)]
    by_cases live : (leg ip).q = 0
    · rw [ite_eq_left (flat.mpr live)]
      simp [bind_ok_iff,require_ok_iff,offPage,kind,live,and_assoc]
    · rw [ite_eq_right (mt flat.mp live)]
      simp [bind_ok_iff,require_ok_iff,offPage,kind,live,and_assoc]
      grind

theorem alias (h : Data s p l r ip layout rec) (room : 440 ≤ s.stackSp.toNat)
    (ok : Approved ip) (active : (leg ip).q ≠ 0)
    (above : s.stackSp.toNat ≤ a.toNat)
    (exec : DefaultPendingWitness.indexed pid a p l r s = .ok () t) :
    s.mem a = ABI.nonDupMarker := by
  rw [DefaultPendingIndexed.parts,bind_ok_iff,OwnerContext.one] at exec
  obtain ⟨u,op,tail⟩ := exec
  have fr := (DefaultPendingIndexed.prepared h (by omega) ok active).1.frame u op
  have := fr.level
  rw [AdlPermitPage.parts] at tail
  cases call : AdlPermitPage.lookup u pid r (s.stackSp-88) with
  | err => rw [call] at tail;contradiction
  | ok rc v =>
    rw [call] at tail
    by_cases nz : rc = 0
    · subst rc
      have f := AdlPermitPage.preserved (by omega) call
      change AdlPermitPage.validate _ _ _ _ _ v = .ok () t at tail
      obtain ⟨_,y,check,_⟩ := (bind_ok_iff ..).mp tail
      obtain ⟨_,_,marker,_⟩ := (bind_ok_iff ..).mp check
      have key := ((requireNonDup_ok_iff ..).mp marker).1
      rw [f.keep a (by omega),fr.keep a above] at key
      exact key
    · simp [nz] at tail

end Program.DefaultPendingMembership
