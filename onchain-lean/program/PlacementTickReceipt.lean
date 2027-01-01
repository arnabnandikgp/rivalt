import PlacementTickVisit

namespace Program.PlacementTickReceipt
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

open PlacementTickWindow (Below)
open TickOldCell (saved)
open TickPriorPage (loaded)
variable {n m : Nat}

open PlacementMemberKeep (Local)
open PlacementTickPage (Read)
open TickCell (entry occupied)

open PlacementTickVisit (Visited)
open TickBefore (indexed)
open TickPriorPage (gate)

theorem visit (pre : View s ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (room : 240 ≤ s.stackSp.toNat) (op : loaded ctx r (ctx+240) s = .ok () t) :
    ∃ a k raw, Visited s t ctx r a extra prior k raw := by
  obtain ⟨a,v,c,w,lookup,cell,gen,count,rfl⟩ := (TickPriorPage.cell ..).mp op
  have initial := PlacementMemberKeep.view pre hi (PlacementMemberKeep.save s ctx r hi)
  obtain ⟨k,raw,page⟩ := PlacementTickPage.page initial
    (by change 128 ≤ s.stackSp.toNat;omega) lookup
  obtain ⟨bound,busy,_,_,fr,num,id⟩ := PlacementTickCell.selected page room cell
  have level : v.stackSp.toNat+128 = s.stackSp.toNat := page.effect.level
  have lev := fr.level
  have low := pre.lo
  have high := page.high
  have below := PlacementTickVisit.outside pre hi page fr
  obtain ⟨offset,stamp,last⟩ := PlacementTickVisit.words pre hi page fr
  have keep := PlacementMemberKeep.pointer w ctx a hi
  refine ⟨a,k,raw,?_,below,PlacementMemberKeep.view (CollectView.advance page.view fr) hi keep,
    SvmState.readU64_writeU64_same ..,last,page.selected,page.size,high,?_,?_⟩
  · change w.stackSp.toNat+240 = _
    omega
  · have finish := PlacementMemberKeep.below keep (by omega)
    apply FundEvent.move page.data
    intro j ge _
    exact (finish.keep j (by omega)).trans (fr.keep j (by omega))
  · rw [← offset]
    refine ⟨bound,busy,?_,?_⟩
    · rw [← num]
      exact UInt32.lt_iff_toNat_lt.mp count
    · rw [← id,gen,stamp]

theorem passed (pre : View s ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (room : 240 ≤ s.stackSp.toNat) (op : indexed ctx r s = .ok () t) :
    ∃ a k raw, Visited s t ctx r a extra prior k raw := by
  rw [TickPriorPage.splitOp,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨u,check,loaded⟩ := op
  have same : u = s := by
    simp only [gate,bind_ok_iff,loadU8_ok_iff,loadU64_ok_iff,require_ok_iff] at check
    grind
  subst u
  exact visit pre hi room loaded

end Program.PlacementTickReceipt
