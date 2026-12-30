import LaneCashWindow

namespace Program.LaneCashTable
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBacking (Allocation)
open LaneEndField (len)
open LaneCashPlan (AccountsPaid journal)
open CollectPoolLocator (Sized Data Layout)
open LaneCashWire (Accounts)
open Governance (Env)
open LaneCashRows (Binding update paidRows)
open LaneCashBank (Bank Result outside)
open CollectTable (Table)
open LaneCashWindow (Window Headers)
variable {s t : SvmState} {ctx : Ptr} {a : Allocation} {pool : Raw} {z : AccountsPaid} {D : Layout}
    {rows : List Raw} {used : List Key} {seq : Ptr} {e : Env} {ac : Accounts} {lk pk : Key}
    {market : UInt32} {w : Raw} {b : Ptr} {plan : LaneCashPlan.Plan} {older : List Key}

theorem identify {a b : Raw} (distinct : (rows.map (·.account.key)).Nodup)
    (ha : a ∈ rows) (hb : b ∈ rows) (eq : a.account.key = b.account.key) : a = b := by
  induction rows with
  | nil => contradiction
  | cons w rows ih =>
    rw [List.map_cons,List.nodup_cons] at distinct
    rcases List.mem_cons.mp ha with rfl|ma <;> rcases List.mem_cons.mp hb with rfl|mb
    · rfl
    · exact False.elim (distinct.1 (List.mem_map.mpr ⟨b,mb,eq.symm⟩))
    · exact False.elim (distinct.1 (List.mem_map.mpr ⟨a,ma,eq⟩))
    · exact ih distinct.2 ma mb

structure Members (D : Layout) (rows : List Raw) (z : AccountsPaid) : Prop where
  binding : Binding D z
  ledger : z.ledger ∈ rows
  pool : z.pool ∈ rows

def validPair (D : Layout) (rows : List Raw) (plan : LaneCashPlan.Plan) :=
  match plan.paid with
  | none => True
  | some z => Members D rows z

theorem pairOk (sz : Sized D rows) (ok : LaneCashPlan.load e ac rows = some (z.ledger,z.pool))
    (keys : LaneCashKeys.Keys e ac lk pk market) : Members D rows z :=
  ⟨LaneCashMapped.size sz ok keys,(LaneCashPair.sizes ok keys).2.2.1,(LaneCashPair.sizes ok keys).2.2.2⟩

theorem shape (sz : Sized D rows) (h : Members D rows z)
    (distinct : (rows.map (·.account.key)).Nodup) (w : Raw) (mem : w ∈ rows) :
    (update z w).account = w.account ∧ (update z w).data.length = w.data.length ∧
      (update z w).executable = w.executable := by
  have len := LaneCashRows.length h.binding (sz w mem)
  refine ⟨?_,len,?_⟩ <;> unfold update <;> split
  · next eq => rw [identify distinct mem h.pool eq]
  · split
    · next eq => rw [identify distinct mem h.ledger eq];rfl
    rfl
  · next eq => rw [identify distinct mem h.pool eq]
  · split
    · next eq => rw [identify distinct mem h.ledger eq];rfl
    rfl

theorem headers (bank : Bank D s ctx rows used) (high : 0x400000000 ≤ D.base)
    (window : Window D rows) (loaded : validPair D rows plan)
    (result : Result D s t ctx rows plan older seq) : Headers D s t rows := by
  have lo := bank.view.lo
  have hi := bank.low
  intro w hw j ge lt
  obtain ⟨above,safe⟩ := window w hw
  apply result.keep j (by omega) (.inr (by omega))
  unfold validPair at loaded
  unfold outside
  cases h : plan.paid with
  | none => trivial
  | some z =>
    rw [h] at loaded
    change Members D rows z at loaded
    have one := safe _ (Or.inl loaded.binding.sizeL)
    have two := safe _ (Or.inr loaded.binding.sizeP)
    rw [loaded.binding.sizeL] at one
    rw [loaded.binding.sizeP] at two
    exact ⟨by omega,by omega,by omega⟩

theorem table (bank : Bank D s ctx rows used) (hdr : Headers D s t rows)
    (loaded : validPair D rows plan) (data : Data D t (journal plan rows)) :
    Table t (s.readU64 (ctx+152)) (journal plan rows) := by
  unfold validPair at loaded
  unfold journal at data ⊢
  cases h : plan.paid with
  | none =>
    rw [h] at data
    simpa only [List.map_id] using LaneCashWindow.rebuild bank.view.tab bank.atPtr hdr id
      (fun _ _ => ⟨rfl,rfl,rfl⟩) (by rw [List.map_id];exact data)
  | some z =>
    rw [h] at loaded data
    change Data D t (paidRows z rows) at data
    change Table t _ (paidRows z rows)
    rw [LaneCashRows.mapped] at data ⊢
    exact LaneCashWindow.rebuild bank.view.tab bank.atPtr hdr (update z)
      (shape bank.sz loaded bank.view.distinct) data

end Program.LaneCashTable
