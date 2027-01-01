import CancelPriorGate

namespace Program.CancelPriorInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame below)
open CollectSequence (bind refused)
open PlacementTickEntry (Aligned header)
open Venue.Release (leg)
open TickMemberFunds (allowed)
open CancelIsolatedPath (prior)
open LaneCashLeg (spent)
variable {s t u v w z : SvmState} {ctx r a l : Ptr} {ip rec layout : Raw}
    {n m : Nat}
open CancelPriorGate (check Valid inspect funds)

/-- Account bytes after allocating the isolated lookup context. No
premise about the funding leg, tick record or number of orders. -/
structure Input (s : SvmState) (ctx r a l : Ptr) (ip rec layout : Raw) : Prop where
  position : BytesAt s a ip.data
  length : ip.data.length = 157
  record : BytesAt s r rec.data
  width : rec.data.length = 124
  scale : BytesAt s l layout.data
  size : layout.data.length = 64
  pos : 0x400000000 ≤ a.toNat
  high : 0x400000000 ≤ r.toNat
  address : 0x400000000 ≤ l.toNat
  limit : ctx.toNat+424 ≤ 0x400000000
  low : s.stackSp.toNat ≤ ctx.toNat
  space : 384 ≤ s.stackSp.toNat

variable (h : Input s ctx r a l ip rec layout)
include h

theorem read (fr : Frame s t n) :
    BytesAt t a ip.data ∧ BytesAt t r rec.data ∧ BytesAt t l layout.data := by
  have := h.pos
  have := h.high
  have := h.address
  have := h.limit
  have := h.low
  exact ⟨OwnerScratch.keepInput h.position (by omega) (below fr),
    OwnerScratch.keepInput h.record (by omega) (below fr),
    OwnerScratch.keepInput h.scale (by omega) (below fr)⟩

theorem checked : GovernCheck.Spec s (check a r l s) (spent s a) (Valid ip rec layout) := by
  have := h.pos
  have := h.limit
  have := h.low
  have := h.space
  have spec := CancelPriorGate.position h.position h.length (by omega) (by omega)
  have rest (x : SvmState) (op : inspect a s = .ok () x) (y : SvmState) :
      (do funds a; header r l : SolanaM Unit) x = .ok () y ↔
        (allowed (word ip 45) (word ip 149) ∧ Aligned rec layout) ∧ y = x := by
    obtain ⟨im,rc,lay⟩ := read h (spec.frame x op)
    rw [bind_ok_iff,OwnerContext.one]
    have hd := PlacementTickEntry.layoutCheck (t:=y) rc h.width lay h.size
    constructor
    · rintro ⟨z,first,last⟩
      obtain ⟨cash,rfl⟩ := (CancelPriorGate.amount im h.length).mp first
      exact ⟨⟨cash,(hd.mp last).1⟩,(hd.mp last).2⟩
    · rintro ⟨⟨cash,align⟩,same⟩
      exact ⟨x,(CancelPriorGate.amount im h.length).mpr ⟨cash,rfl⟩,hd.mpr ⟨align,same⟩⟩
  constructor
  · unfold GovernProof.Success Valid
    constructor
    · rintro ⟨y,ok⟩
      obtain ⟨⟨⟩,x,op,last⟩ := (bind_ok_iff ..).mp ok
      exact ⟨spec.iff.mp ⟨x,op⟩,((rest x op y).mp last).1⟩
    · rintro ⟨good,yes⟩
      obtain ⟨x,op⟩ := spec.iff.mpr good
      exact ⟨x,(bind_ok_iff ..).mpr ⟨(),x,op,(rest x op x).mpr ⟨yes,rfl⟩⟩⟩
  · intro y ok
    obtain ⟨⟨⟩,x,op,last⟩ := (bind_ok_iff ..).mp ok
    rw [((rest x op y).mp last).2]
    exact spec.frame _ op

theorem data (op : check a r l s = .ok () t) : PlacementSite.Data t ctx a r l ip rec layout := by
  have fr := (checked h).frame t op
  obtain ⟨valid,_,apart⟩ := (checked h).iff.mp ⟨t,op⟩
  obtain ⟨im,rc,lay⟩ := read h fr
  have := fr.level
  have := CancelPriorGate.cost s a
  have := h.pos
  have := h.limit
  have := h.low
  have := h.space
  exact ⟨⟨im,h.length,valid,by omega,by omega,by omega⟩,rc,h.width,h.high,lay,h.size,h.limit,apart⟩

end Program.CancelPriorInput
