import PlacementTickFind

namespace Program.PlacementTickPage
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

open CollectLookup (mark)

theorem pick (view : View s ctx extra prior) (key : KeyAt s q k)
    (ok : findPage ctx q s = .ok acc t) :
    Effect s t ctx 0 ∧ View t ctx extra (k :: prior) ∧
    ∃ raw, RiskWire.lookup extra k = some raw ∧ Image (input t) acc raw := by
  have hi := view.hi
  obtain ⟨left,seek,le,post⟩ := CollectSearch.search extra key
    (CollectTable.entries view.tab) view.size
  have result := TickSelect.selected (ctx:=ctx) seek rfl rfl le
  cases sel : RiskWire.lookup extra k with
  | none =>
    rw [sel] at post
    have zero : left = 0 := post
    rw [result,ite_eq_left zero] at ok
    contradiction
  | some raw =>
    rw [sel] at post
    obtain ⟨nz,item,addr,_,skip⟩ := post
    have nonzero : left ≠ 0 := by intro z;rw [z,UInt64.toNat_zero] at nz;omega
    let i := s.readU64 (ctx+24)-left
    have small : i.toNat < 64 := by
      unfold i
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le),view.size]
      have cap := view.cap
      omega
    have stable := CollectLookup.stable (ctx:=ctx) s i (by omega)
    rw [result,ite_eq_right nonzero,bind (skip _ stable)] at ok
    obtain ⟨rfl,rfl⟩ := PlacementSeekWindow.addr ok
    obtain ⟨a,op,im⟩ := CollectTable.read view.tab item
    rw [skip s (fun _ _ => rfl)] at op
    cases op
    have fr := CollectView.marked view i
    refine ⟨fr,?_,raw,rfl,CollectTable.moved stable im⟩
    have ref := RiskWire.lookup_bound sel
    apply CollectView.transport view fr
    · rw [← ref.2]
      exact CollectTracked.add view.distinct view.tracked item (CollectLookup.bit s ctx i small)
    · intro j m
      rcases List.mem_cons.mp m with rfl|old
      · exact ⟨raw,ref⟩
      · exact view.known j old

structure Read (s t : SvmState) (ctx r dst a : Ptr) (extra : List Raw)
    (prior : List Key) (k : Key) (raw : Raw) : Prop where
  effect : Effect s t ctx 128
  view : View t ctx extra (k :: prior)
  returned : Address.result (search s ctx r dst) (buffer s+88) = some k
  selected : RiskWire.lookup extra k = some raw
  size : raw.data.length = 4393
  data : BytesAt t a raw.data
  high : 0x400000000 ≤ a.toNat

theorem page (view : View s ctx extra prior) (room : 128 ≤ s.stackSp.toNat)
    (ok : Tick.page ctx r dst s = .ok a t) :
    ∃ k raw, Read s t ctx r dst a extra prior k raw := by
  rw [TickSelect.splitOp,bind_ok_iff] at ok
  obtain ⟨⟨buf,pid⟩,v,found,next⟩ := ok
  have hi := view.hi
  obtain ⟨rfl,rfl,fr,k,key,answer⟩ := PlacementTickFind.found room view.lo (by omega) found
  rw [bind_ok_iff] at next
  obtain ⟨acc,w,look,check⟩ := next
  obtain ⟨effect,marked,raw,sel,im⟩ := pick (CollectView.advance view fr) key look
  have lo := marked.lo
  obtain ⟨rfl,rfl,sz⟩ := PlacementTickFind.result im (by omega) check
  exact ⟨k,raw,CollectView.chain (CollectView.same fr ctx) effect,marked,answer,sel,sz,
    (CollectTable.image im (by omega)).bytes,im.above⟩

end Program.PlacementTickPage
