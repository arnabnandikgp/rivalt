import CrossDeficitSerialized

namespace Program.CrossDeficitSession
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitPlan (Track step sequence session revision fits)
open CrossDeficitTable (encoded widthHeld)
open CrossDeficitPublish (Published)
variable {s t u : SvmState} {p ctx ma q : Ptr} {a : Track} {bytes updates : Bytes} {off len : Nat}

open CrossDeficitSerialized (payload size splice)
open CrossDeficitInsert (Table)
open CrossDeficitVisible (View)
variable {ls : List Nat}

/-- The visible vector can be shorter than the logical candidate while the
instruction is in progress. This image is required only after the room check. -/
structure Buffered (s u : SvmState) (q : Ptr) (b : Bundle) (a : Track) : Prop where
  initial : BytesAt s q b.s.raw.data
  active : byte b.s.raw 98 = 0
  live : ∃ ls, View b.s.raw.data.length a ls [] ∧ Table u (q+99) ls
  keep : ∀ j : Ptr, q.toNat ≤ j.toNat → j.toNat < q.toNat+b.s.raw.data.length →
    (j.toNat < q.toNat+99 ∨ q.toNat+103+4*a.markets.length ≤ j.toNat) → u.mem j = s.mem j
  endPos : q.toNat+b.s.raw.data.length < 2^64

theorem written (im : Buffered s u q b a) (ok : fits b a) (out : Published u t ctx ma q b xs a)
    (low : ctx.toNat+256 ≤ ma.toNat) (apart : ma.toNat+162 ≤ q.toNat) :
    BytesAt t q (session b a) := by
  obtain ⟨ls,visible,table⟩ := im.live
  rw [visible.complete ok] at table
  have total := im.endPos
  unfold fits at ok
  have mm : (ma+101).toNat = ma.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have ss : (q+90).toNat = q.toNat+90 := u64_add_ofNat_toNat_noWrap (k:=90) (by omega)
  have flag : (q+98).toNat = q.toNat+98 := u64_add_ofNat_toNat_noWrap (k:=98) (by omega)
  have vector : (q+99).toNat = q.toNat+99 := u64_add_ofNat_toNat_noWrap (k:=99) (by omega)
  have flagEq : t.mem (q+98) = 0 := by
    rw [out.keep _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega),
      im.keep _ (by omega) (by omega) (.inl (by omega))]
    exact (AccountImage.asByte im.initial 98 (by omega)).trans im.active
  have flat : Output.Span t (q+98) [0] := by
    intro i hi
    have : i = 0 := by simp at hi;omega
    subst i
    simpa using flagEq
  have held := CrossDeficitTable.image table (by omega)
  have final : BytesAt t (q+99) (encoded a.markets) :=
    FundEvent.move held (fun j ge _ =>
      out.keep j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))
  have body : Output.Span t (q+90) (payload b a) := by
    have suffix : Output.Span t (q+90+UInt64.ofNat 9) (encoded a.markets) := by
      rw [UInt64.add_assoc];exact final.data
    have one : Output.Span t (q+90+UInt64.ofNat 8) [0] := by rw [UInt64.add_assoc];exact flat
    exact Output.join (by rw [List.length_append,width];rfl)
      (Output.join (width ..) out.session.data one) suffix
  rw [CrossDeficitSerialized.layout]
  refine splice im.initial (by omega) (size b a) body ?_
  intro j ge lt no
  exact (out.keep j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)).trans
    (im.keep j ge lt (by omega))

end Program.CrossDeficitSession
