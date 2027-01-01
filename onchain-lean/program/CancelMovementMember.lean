import CancelMovementBranch

namespace Program.CancelMovementMember
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMemberDecision (kind Built)
open PlacementMemberSource (Source)
open TickMemberRead (orders)
open Venue.Release (leg)
open PlacementSite (Data origin site shard)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {ctx a l r held dest : Ptr} {ip rec layout : Raw}
open CancelMovementSlot (count changed preserved)
open CancelMovement (prepare plan select check)
open CancelMovementBranch (target)
open PlacementMemberWidth (Eligible)
open TickMemberImage (Image)
open TickMemberTag (tag)

def admitted (ip layout : Raw) := Eligible ip (word ip 45) (word ip 149) (word layout 46)

def idleBytes (ip : Raw) : Bytes :=
  if orders ip then 2 :: Creation.zeros 26 else Creation.zeros 27

structure Prepared (s t : SvmState) (ctx a l : Ptr) (ip layout : Raw) : Prop where
  eligible : admitted ip layout
  built : Built s t ctx a l ip
  index : t.readU8 (ctx+240) = kind ip
  idle : kind ip ≠ 1 → BytesAt t (ctx+240) (idleBytes ip)
  live : kind ip = 1 → TickLocate.valid (site ip layout) ∧
    Mark t (ctx+240) (site ip layout) (origin ip)

theorem route (s : SvmState) (ctx a l : Ptr) :
    prepare ctx a l s = LaneCashPriorImage.make ctx a l s s := by
  rw [prepare,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)]
  rfl

variable (h : Source s ctx a ip) (scale : s.readU64 (l+46) = word layout 46)
include h scale

theorem decision :
    ((∃ t, prepare ctx a l s = .ok () t) ↔ admitted ip layout) ∧
    (∀ t, prepare ctx a l s = .ok () t → Built s t ctx a l ip) := by
  have cash : s.readU64 (a+45) = word ip 45 := OwnerRead.wordAt h.data 45 (by rw [h.size];decide)
  have fraction : s.readU64 (a+149) = word ip 149 :=
    OwnerRead.wordAt h.data 149 (by rw [h.size];decide)
  have gate := PlacementMemberWidth.decision (cash:=s.readU64 (a+45)) (scale:=s.readU64 (l+46)) h
  constructor
  · simp only [route]
    rw [admitted,←cash,←fraction,←scale]
    exact gate.1
  · intro t ok
    rw [route] at ok
    exact gate.2 t ok

theorem prepared (ok : prepare ctx a l s = .ok () t) : Prepared s t ctx a l ip layout := by
  have gate := decision h scale
  have good := gate.1.mp ⟨t,ok⟩
  have built := gate.2 t ok
  refine ⟨good,built,(TickMemberTag.classification built).1,?_,?_⟩
  · intro quiet
    obtain ⟨_,fields⟩ := built
    unfold idleBytes
    split
    · next pending =>
      rw [ite_eq_left pending] at fields
      exact fields.2
    · next free =>
      have flat : (leg ip).q = 0 := by
        apply Classical.byContradiction
        intro nonzero
        exact quiet ((TickMemberTag.indexed ..).mpr ⟨Bool.eq_false_iff.mpr free,nonzero⟩)
      rw [ite_eq_right free,ite_eq_left flat] at fields
      exact fields.2
  · intro active
    obtain ⟨off,nz⟩ := (TickMemberTag.indexed ..).mp active
    obtain ⟨small,qty⟩ := LaneCashFields.priorBound h.valid
    obtain ⟨limits,whole⟩ := BankReleaseMark.limits good.2.1 small nz qty
    have cash : s.readU64 (a+45) = word ip 45 := OwnerRead.wordAt h.data 45 (by rw [h.size];decide)
    have fraction : s.readU64 (a+149) = word ip 149 :=
      OwnerRead.wordAt h.data 149 (by rw [h.size];decide)
    obtain ⟨header,fields⟩ := built
    simp only [off,Bool.false_eq_true,ite_false,ite_eq_right nz,cash,fraction,scale] at fields
    refine ⟨?_,fields.2.2,fields.2.1,by rw [header,cash];exact whole,limits⟩
    rcases good.2.2 with pending | flat | fits
    · rw [off] at pending;contradiction
    · exact (nz flat).elim
    · exact fits

end Program.CancelMovementMember
