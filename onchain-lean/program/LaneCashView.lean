import LaneCashTable

namespace Program.LaneCashView
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (AccountsPaid journal witnesses)
open CollectPoolLocator (Layout)
open CollectMask (Tracked)
open LaneCashBank (Bank Result)
open LaneCashWindow (Window)
open LaneCashTable (validPair)
variable {s t : SvmState} {ctx : Ptr} {i : Nat} {z : AccountsPaid} {D : Layout} {rows : List Raw}
    {seq : Ptr} {w : Raw} {plan : LaneCashPlan.Plan} {older : List Key} {steps : List Key}

theorem projection (plan : LaneCashPlan.Plan) (rows : List Raw) :
    ∃ f, journal plan rows = rows.map f ∧ ∀ w, (f w).account.key = w.account.key := by
  unfold journal
  cases plan.paid with
  | none => exact ⟨id,by simp,fun _ => rfl⟩
  | some z => exact ⟨_,LaneCashRows.mapped z rows,LaneCashRows.key z⟩

theorem names (plan : LaneCashPlan.Plan) (rows : List Raw) :
    (journal plan rows).map (·.account.key) = rows.map (·.account.key) := by
  obtain ⟨f,map,key⟩ := projection plan rows
  rw [map,List.map_map]
  exact List.map_congr_left (fun w _ => key w)

theorem tracking {mask : Ptr} (h : Tracked mask rows steps) (plan : LaneCashPlan.Plan) :
    Tracked mask (journal plan rows) steps := by
  obtain ⟨f,map,key⟩ := projection plan rows
  rw [map]
  intro j
  rw [h j,List.getElem?_map]
  cases rows[j]? <;> simp [key]

theorem known (h : ∀ k ∈ steps, ∃ w ∈ rows, w.account.key = k) (plan : LaneCashPlan.Plan) :
    ∀ k ∈ steps, ∃ w ∈ journal plan rows, w.account.key = k := by
  obtain ⟨f,map,key⟩ := projection plan rows
  intro k member
  obtain ⟨w,mem,eq⟩ := h k member
  exact ⟨f w,by rw [map];exact List.mem_map_of_mem mem,(key w).trans eq⟩

theorem view (bank : Bank D s ctx rows steps) (high : 0x400000000 ≤ D.base)
    (window : Window D rows) (loaded : validPair D rows plan)
    (result : Result D s t ctx rows plan older seq) :
    Bank D t ctx (journal plan rows) (witnesses plan ++ older) := by
  have lo := bank.view.lo
  have hi := bank.low
  have level := result.depth
  have size := LaneCashOutcome.journalSize plan rows
  have hdr := LaneCashTable.headers bank high window loaded result
  have word (i : Nat) (bound : i ≤ 152) (sep : i+8 ≤ 32 ∨ 40 ≤ i) :
      t.readU64 (ctx+UInt64.ofNat i) = s.readU64 (ctx+UInt64.ofNat i) := by
    have pos : (ctx+UInt64.ofNat i).toNat = ctx.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j _ _ => result.below j (by omega) (by omega) (by omega))
  have cur : t.readU64 (ctx+152) = s.readU64 (ctx+152) := word 152 (by decide) (by decide)
  have count : t.readU64 (ctx+24) = s.readU64 (ctx+24) := word 24 (by decide) (by decide)
  refine ⟨⟨by omega,bank.view.hi,?_,?_,by rw [size];exact bank.view.cap,
      by rw [names];exact bank.view.distinct,tracking result.mask plan,known result.known plan⟩,
    by rw [cur];exact result.located,result.sizes,bank.apart,hi⟩
  · rw [cur];exact LaneCashTable.table bank hdr loaded result.data
  · rw [count,size];exact bank.view.size

end Program.LaneCashView
