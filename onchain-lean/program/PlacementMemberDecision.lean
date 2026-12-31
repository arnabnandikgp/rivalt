import PlacementMemberWidth
import LaneCashPriorImage

namespace Program.PlacementMemberDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open TickMemberWeight (Words member)
open TickMemberFrame (Separate)
open TickMemberRead (orders)
open Venue.Release (leg)
open WideMemory (value Fits)
open WideDivide (pack)
variable {s t u v w : SvmState} {ctx ip r l dst q cash fraction scale : Ptr} {raw : Raw}

open PlacementMemberSource (Source Sized inputs)
open TickMemberFunds (allowed)
open TickMemberImage (LocationOK Image)
open TickMemberTag (tag)

open PlacementMemberWidth (Eligible)
open TickBefore (check indexed)
open TickMemberRoute (branch)
open LaneCashPriorImage (make)

def kind (raw : Raw) := tag (leg raw) (orders raw)

def Built (s t : SvmState) (ctx ip l : Ptr) (raw : Raw) :=
  Image s t (ctx+240) (s.readU64 (ip+45)) (s.readU64 (ip+149)) (s.readU64 (l+46))
    (leg raw) (orders raw)

def Valid (s : SvmState) (ip r l : Ptr) (raw : Raw) :=
  Eligible raw (s.readU64 (ip+45)) (s.readU64 (ip+149)) (s.readU64 (l+46)) ∧
  kind raw = s.readU8 (r+81) ∧ (kind raw = 2 → value s (r+92) = 0)

variable (h : Source s ctx ip raw) (apart : ctx.toNat+424 ≤ r.toNat)
    (endAt : r.toNat+124 ≤ 2^64)
include h apart endAt

theorem route (op : make ctx ip l s s = .ok () t) (built : Built s t ctx ip l raw) :
    Tick.before ctx r ip l s =
      if kind raw = s.readU8 (r+81) ∧ (kind raw = 2 → value s (r+92) = 0) then
        if kind raw = 1 then indexed ctx r t else .ok () t
      else .err 6023 t := by
  obtain ⟨id,n,fr⟩ := TickMemberTag.classification built
  have low := h.low
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have total : (r+92).toNat = r.toNat+92 := u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have prior : t.readU8 (r+81) = s.readU8 (r+81) := fr.keep _ (by omega) (by omega)
  have amount : value t (r+92) = value s (r+92) := by
    apply WideMemory.unchanged (by unfold Fits;omega)
    intro j lo hi
    exact fr.keep j (by omega) (by omega)
  have read : loadU8 (ctx+240) 0 t = .ok (kind raw) t := by
    simp only [loadU8,rawLoadU8,UInt64.add_zero,id,kind]
  rw [LaneCashPriorImage.route,bind op,bind read,TickBefore.validate,prior,amount]

theorem decision :
    Tick.before ctx r ip l s = .ok () u ↔
      Valid s ip r l raw ∧ ∃ t, make ctx ip l s s = .ok () t ∧ Built s t ctx ip l raw ∧
        (if kind raw = 1 then indexed ctx r t else .ok () t) = .ok () u := by
  have gate := PlacementMemberWidth.decision (cash:=s.readU64 (ip+45)) (scale:=s.readU64 (l+46)) h
  cases call : make ctx ip l s s with
  | err code t =>
    rw [LaneCashPriorImage.route,refused call]
    simp
  | ok a t =>
    cases a
    have ok := gate.1.mp ⟨t,call⟩
    have built : Built s t ctx ip l raw := gate.2 t call
    rw [route h apart endAt call built]
    constructor
    · split
      · next matchOk =>
        intro rest
        exact ⟨⟨ok,matchOk⟩,t,rfl,built,rest⟩
      · intro bad;contradiction
    · rintro ⟨⟨_,matchOk⟩,v,same,_,rest⟩
      cases same
      rw [ite_eq_left matchOk]
      exact rest

end Program.PlacementMemberDecision
