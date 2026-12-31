import PlacementTickPage

namespace Program.PlacementTickCell
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open TickAddress (buffer args search)
open TickSelect (derivePage findPage header)
open CollectSequence (bind refused)
open CollectView (View Effect)
open CollectTable (input)
open AccountImage (KeyAt)
variable {s t u v w : SvmState} {ctx r dst buf pid acc p a q : Ptr}
    {k : Key} {raw : Raw} {extra : List Raw} {prior : List Key}

open PlacementTickPage (Read)
open TickCell (entry occupied)
variable {c : Ptr}

theorem bound (ok : Tick.cellAt a dst s = .ok c t) :
    (s.readU8 (dst+10)).toNat < 64 := by
  rw [Tick.cellAt,bind (RouteRule.byteLoad ..),bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,check,_⟩ := ok
  rw [require_ok_iff,decide_eq_true_eq,UInt64.lt_iff_toNat_lt,UInt8.toNat_toUInt64] at check
  exact check.1

theorem selected (page : Read s t ctx r dst a extra prior k raw)
    (room : 240 ≤ s.stackSp.toNat)
    (op : Tick.cellAt a dst t = .ok c u) :
    let i := (t.readU8 (dst+10)).toNat
    i < 64 ∧ occupied raw i ∧ TickInspect.valid (entry raw i) (TickInspect.signLot t dst) ∧
      c = TickCell.ptr a i ∧ Frame t u 112 ∧
      (u.readU32 c).toNat = (entry raw i).count ∧
      (u.readU64 (c+4)).toNat = (entry raw i).generation := by
  have i := bound op
  have lev := page.effect.level
  have hi := page.high
  have low := page.view.lo
  have sz := page.view.hi
  have above : t.stackSp.toNat ≤ a.toNat := by omega
  obtain ⟨v,fr,run⟩ := TickInspect.selected page.data page.size above (by omega) i
    (m:=dst) (UInt8.ofNat_toNat).symm
  obtain ⟨busy,valid,rfl,rfl⟩ := (run _ _).mp op
  have data := TickCell.decoded page.data page.size i
  obtain ⟨pos,cap,_,_⟩ := TickCell.room page.data page.size i
  have fits := page.data.fits
  have size := page.size
  obtain ⟨count,generation⟩ := TickInspect.reads (p:=TickCell.ptr a (t.readU8 (dst+10)).toNat)
    fr ⟨by omega,by omega,by omega⟩
  refine ⟨i,busy,valid,rfl,fr,?_,?_⟩
  · rw [count]
    exact congrArg Venue.Tick.Cell.count data
  · rw [generation]
    exact congrArg Venue.Tick.Cell.generation data

end Program.PlacementTickCell
