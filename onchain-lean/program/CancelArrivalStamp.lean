import CancelArrivalRoute

namespace Program.CancelArrivalStamp
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickPath (Site)
open TickCell (entry occupied)
open TickHandoff (outsidePage)
open PlacementSite (origin site shard)
open CancelMovementBranch (target)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v w : SvmState} {ctx r l cap next : Ptr}
    {rec ip layout raw : Raw} {b : Site} {d : Venue.Tick.Cell} {loc : Bytes}
open CancelArrivalRoute (Record Live accepted stamp log)
open TickRecord (update)
variable {event : Bytes} {n : Nat}

/-- A membership event consumes scratch and precedes the stamp. The
record's sequence and nonce are both outside this store. -/
structure Saved (s t : SvmState) (r : Ptr) (rec : Raw) (loc event : Bytes) (n : Nat) : Prop where
  length : loc.length = 27
  record : BytesAt t r (update rec loc).data
  level : t.stackSp.toNat+n = s.stackSp.toNat
  trace : traceOf t = traceOf (OwnerTriple.logged s [event])
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat (r+81) 27 j → t.mem j = s.mem j

theorem stampAfter (h : Record s ctx r rec) (data : BytesAt s (ctx+240) loc) (len : loc.length = 27)
    (post : GovernEmit.Emits s v event) (level : v.stackSp.toNat+n = s.stackSp.toNat) :
    ∃ u, memcpy (r+81) (ctx+240) 27 v = .ok () u ∧ Saved s u r rec loc event n := by
  have low := h.low
  have sep := h.sep
  have size := h.size
  have fit := h.data.fits
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have span : OwnerBytes.Span (r+81) (ctx+240) 27 := by
    have num : (27:Ptr).toNat = 27 := rfl
    exact ⟨by omega,by omega,by omega⟩
  have record : BytesAt v r rec.data :=
    FundEvent.move h.data (fun j ge _ => post.keep j (by omega))
  have member : BytesAt v (ctx+240) loc :=
    FundEvent.move data (fun j ge _ => post.keep j (by omega))
  obtain ⟨op,write⟩ := CreateStore.copy record member 81 27 len (by decide)
    (by change 81+27 ≤ _;omega) (.inr (by omega))
  exact ⟨_,op,len,write.data,level,write.quiet.trans post.trace,
    fun j ge away => (OwnerBytes.outside v _ _ _ span j away).trans (post.keep j ge)⟩

theorem finish (s : SvmState) (ctx r l : Ptr) :
    CancelArrival.finish ctx r l s =
      (CancelArrival.move ctx r l (s.readU64 (r+108)+1) >>= fun _ =>
        memcpy (r+81) (ctx+240) 27) s := by
  rw [CancelArrival.finish,bind (RouteRule.wordLoad ..)]

theorem idle (h : Record s ctx r rec) (no : s.readU8 (ctx+240) ≠ 1)
    (data : BytesAt s (ctx+240) loc) (len : loc.length = 27)
    (depth : 112 ≤ s.stackSp.toNat) (l : Ptr) :
    ∃ t, CancelArrival.finish ctx r l s = .ok () t ∧
      Saved s t r rec loc (PlaceMovement.event rec.data (s.readU64 (r+108)+1).toNat) 112 := by
  have low := h.low
  have sep := h.sep
  let next := s.readU64 (r+108)+1
  obtain ⟨v,op,emits⟩ := PlaceMovement.emit ⟨h.data,by omega⟩ (Nat.le_of_eq h.size.symm) depth next
  have level : v.stackSp.toNat+112 = s.stackSp.toNat := by
    rw [PlacementDepartureLevel.idle op,u64_sub_toNat_noWrap (by exact depth),
      show (112:Ptr).toNat = 112 by rfl]
    omega
  obtain ⟨t,copy,out⟩ := stampAfter h data len emits level
  rw [finish]
  exact ⟨t,(bind_ok_iff ..).mpr ⟨(),v,by rw [CancelArrivalRoute.absent no];exact op,copy⟩,out⟩

end Program.CancelArrivalStamp
