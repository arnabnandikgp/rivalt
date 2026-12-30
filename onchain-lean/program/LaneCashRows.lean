import LaneCashImage

namespace Program.LaneCashRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBacking (Allocation)
open LaneEndField (same len)
open LaneEndWire (set)
open LaneCashPlan (AccountsPaid out journal)
open CollectPoolLocator (Located Sized Layout)
open LaneCashWire (Accounts)
open LaneCashImage (poolBytes)
variable {a : Allocation} {z : AccountsPaid} {D : Layout} {rows : List Raw} {used : List Key}
    {cursor : Ptr} {ac : Accounts} {x : Portfolio.Row} {y : LaneCashMove.Funds} {w : Raw}

def paidRows (z : AccountsPaid) (rows : List Raw) :=
  Venue.Tick.replace (Venue.Tick.replace rows (LaneEndLedger.record z.ledger z.allocation.ledger))
    {z.pool with data := poolBytes z.pool z.allocation}

def update (z : AccountsPaid) (w : Raw) :=
  if w.account.key = z.pool.account.key then {z.pool with data := poolBytes z.pool z.allocation}
  else if w.account.key = z.ledger.account.key then LaneEndLedger.record z.ledger z.allocation.ledger
  else w

theorem journalPaid (ac : Accounts) (x : Portfolio.Row) (y : LaneCashMove.Funds)
    (z : AccountsPaid) (used : List Key) (rows : List Raw) :
    journal (out ac x y (some z) used) rows = paidRows z rows := rfl

theorem key (z : AccountsPaid) (w : Raw) : (update z w).account.key = w.account.key := by
  unfold update
  split
  · next eq => exact eq.symm
  split
  · next eq => exact eq.symm
  rfl

theorem mapped (z : AccountsPaid) (rows : List Raw) : paidRows z rows = rows.map (update z) := by
  rw [paidRows,Venue.Tick.replace,Venue.Tick.replace,List.map_map]
  apply List.map_congr_left
  intro w _
  simp only [Function.comp_apply,beq_iff_eq,update]
  simp only [show (LaneEndLedger.record z.ledger z.allocation.ledger).account.key =
    z.ledger.account.key by rfl]
  by_cases eq : w.account.key = z.ledger.account.key
  · rw [ite_eq_left eq]
    simp only [show (LaneEndLedger.record z.ledger z.allocation.ledger).account.key =
      z.ledger.account.key by rfl,eq]
  · rw [ite_eq_right eq]

theorem ledgerSize (lenL : z.ledger.data.length = 76) :
    (LaneEndLedger.record z.ledger z.allocation.ledger).data.length = 76 := by
  have a : 44+8 ≤ z.ledger.data.length := by omega
  have b : 60+8 ≤ (set z.ledger 44 8 z.allocation.ledger.active).data.length := by rw [len a];omega
  rw [LaneEndLedger.record,len (by rw [len b,len a];omega),len b,len a,lenL]

theorem poolSize (lenP : z.pool.data.length = 88) : (poolBytes z.pool z.allocation).length = 88 :=
  (overwrite _ _ 48 (by simp [lenP,width])).1.trans lenP

structure Binding (D : Layout) (z : AccountsPaid) : Prop where
  ledger : z.ledger.data.length = 76
  shard : z.pool.data.length = 88
  sizeL : D.size z.ledger.account.key = 76
  sizeP : D.size z.pool.account.key = 88

theorem length (h : Binding D z) (sz : D.size w.account.key = w.data.length) :
    (update z w).data.length = w.data.length := by
  unfold update
  split
  · next eq => rw [← sz,eq,h.sizeP];exact poolSize h.shard
  split
  · next eq => rw [← sz,eq,h.sizeL];exact ledgerSize h.ledger
  rfl

theorem locations (h : Binding D z) (atPtr : Located D.ptr cursor rows) (sz : Sized D rows) :
    Located D.ptr cursor (paidRows z rows) ∧ Sized D (paidRows z rows) := by
  rw [mapped]
  induction rows generalizing cursor with
  | nil => exact ⟨trivial,by simp [Sized]⟩
  | cons a rows ih =>
    have same := length h (sz a (by simp))
    obtain ⟨loc,fit⟩ := ih atPtr.2 (fun r hr => sz r (List.mem_cons_of_mem _ hr))
    rw [List.map_cons]
    refine ⟨⟨by rw [key,atPtr.1],?_⟩,?_⟩
    · unfold CollectSearch.following at *
      rw [same]
      exact loc
    · intro b hb
      rcases List.mem_cons.mp hb with rfl | rest
      · rw [key,same];exact sz a (by simp)
      · exact fit b rest

end Program.LaneCashRows
