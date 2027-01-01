import CancelDistinctWindow

namespace Program.CancelDistinctPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
variable {s t u v w z bank : SvmState} {ctx p len acc : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat}
open BankTable (descriptor)
variable {r dst pagePtr cell : Ptr} {raw : Raw} {k : Key}
open AccountView (dataPtr)
open CancelDistinctWindow (Passive pick localStep)
open CancelAliasWindow (advance)

theorem read (hi : ctx.toNat+424 ≤ s.stackSp.toNat) (pass : Passive xs)
    (win : Window s t p xs len ctx m) (room : 128 ≤ t.stackSp.toNat)
    (ok : Tick.page ctx r dst t = .ok pagePtr u) :
    Window s u p xs len ctx (m+128) ∧ CollectView.Effect t u ctx 128 ∧
    ∃ raw : Raw, raw.data.length = 4393 ∧ BytesAt u pagePtr raw.data ∧
      0x400000000 ≤ pagePtr.toNat ∧ ∃ j, 7 ≤ j ∧ j < xs.length ∧
        (descriptor xs j).isDup = false ∧ pagePtr = dataPtr (accPtr p xs j) ∧
        raw = BankTable.record s p xs j := by
  rw [TickSelect.splitOp,bind_ok_iff] at ok
  obtain ⟨⟨buf,pid⟩,v,found,next⟩ := ok
  have top := s.stackSp.toNat_lt
  obtain ⟨rfl,rfl,fr,k,key,_⟩ := PlacementTickFind.found room win.lo (by omega) found
  rw [bind_ok_iff] at next
  obtain ⟨acc,w,look,check⟩ := next
  obtain ⟨later,mark,j,low,lt,eq,orig,im⟩ := pick pass (advance win fr) key look
  have lo := later.lo
  have cap : s.stackSp.toNat ≤ 0x400000000 := win.view.bank.low
  obtain ⟨rfl,rfl,sz⟩ := PlacementTickFind.result im (by omega) check
  exact ⟨later,CollectView.chain (CollectView.same fr _) mark,_,sz,(CollectTable.image im (by omega)).bytes,im.above,j,low,lt,orig,by rw [eq],rfl⟩

theorem passed (hi : ctx.toNat+424 ≤ s.stackSp.toNat) (pass : Passive xs)
    (win : Window s t p xs len ctx m) (room : 240 ≤ t.stackSp.toNat)
    (op : TickBefore.indexed ctx r t = .ok () u) :
    Window s u p xs len ctx (m+240) := by
  rw [TickPriorPage.splitOp,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨z,check,loaded⟩ := op
  have same : z = t := by
    simp only [TickPriorPage.gate,bind_ok_iff,loadU8_ok_iff,loadU64_ok_iff,require_ok_iff] at check
    grind
  subst z
  obtain ⟨ptr,v,c,w,lookup,cell,_,_,rfl⟩ := (TickPriorPage.cell ..).mp loaded
  have cap : s.stackSp.toNat ≤ 0x400000000 := win.view.bank.low
  have top : ctx.toNat+424 ≤ 0x400000000 := by omega
  have saved := localStep win hi (PlacementMemberKeep.save t ctx r top)
  obtain ⟨afterLookup,_,row,sz,data,high,_⟩ := read hi pass saved
    (by change 128 ≤ t.stackSp.toNat;omega) lookup
  have lev := win.view.frame.level
  have level := afterLookup.view.frame.level
  have fr := PlacementAliasTick.cellFrame sz data (by omega) (by omega) cell
  have last := localStep (advance afterLookup fr) hi (PlacementMemberKeep.pointer w ctx ptr top)
  exact last

end Program.CancelDistinctPage
