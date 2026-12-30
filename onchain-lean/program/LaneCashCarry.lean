import LaneCashView

namespace Program.LaneCashCarry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (journal)
open CollectPoolLocator (Data Layout)
open LaneCashWire (Accounts money)
open LaneCashProvisional (ms ps)
open LaneCashBank (Bank)
open LaneCashProvision (Original)
open CollectTable (Table)
open LaneCashWindow (Window Headers)
variable {s t u : SvmState} {ctx ip : Ptr} {i : Nat} {D : Layout} {rows : List Raw}
    {used : List Key} {ac : Accounts} {x : Portfolio.Row} {w : Raw} {m r : Ptr} {d : Nat}
    {plan : LaneCashPlan.Plan} {keyPtr : Ptr} {steps : List Key}

theorem window (h : Window D rows) (plan : LaneCashPlan.Plan) : Window D (journal plan rows) := by
  obtain ⟨f,eq,name⟩ := LaneCashView.projection plan rows
  rw [eq]
  intro r mem
  obtain ⟨w,hit,rfl⟩ := List.mem_map.mp mem
  rw [name]
  exact h w hit

def Stable (D : Layout) (s t : SvmState) (ctx : Ptr) :=
  t.stackSp.toNat ≤ ctx.toNat ∧
  (∀ j : Ptr, D.base ≤ j.toNat → t.mem j = s.mem j) ∧
  ∀ j : Ptr, ctx.toNat+24 ≤ j.toNat → j.toNat < ctx.toNat+40 ∨
    (ctx.toNat+152 ≤ j.toNat ∧ j.toNat < ctx.toNat+160) → t.mem j = s.mem j

theorem carry (h : Window D rows) (bank : Bank D s ctx rows used) (move : Stable D s t ctx) :
    Bank D t ctx rows used := by
  obtain ⟨level,above,held⟩ := move
  have low := bank.low
  have original := CollectPoolLocator.original (d:=D) bank.view.tab bank.atPtr
  have data : Data D t rows := by
    intro w mem
    have bound := (h w mem).1
    exact FundEvent.move (original w mem) (fun j _ _ => above j (by omega))
  have headers : Headers D s t rows := by
    intro w mem j ge lt
    have bound := (h w mem).1
    exact above j (by omega)
  have table : Table t (s.readU64 (ctx+152)) rows := by
    simpa only [List.map_id] using LaneCashWindow.rebuild bank.view.tab bank.atPtr headers id
      (fun _ _ => ⟨rfl,rfl,rfl⟩) (by rw [List.map_id];exact data)
  have word (i : Nat) (off : 24 ≤ i ∧ i ≤ 32 ∨ i = 152) :
      t.readU64 (ctx+UInt64.ofNat i) = s.readU64 (ctx+UInt64.ofNat i) := by
    have pos : (ctx+UInt64.ofNat i).toNat = ctx.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => held j (by omega) (by omega))
  have cur : t.readU64 (ctx+152) = s.readU64 (ctx+152) := word 152 (by decide)
  have count : t.readU64 (ctx+24) = s.readU64 (ctx+24) := word 24 (by decide)
  have mask : t.readU64 (ctx+32) = s.readU64 (ctx+32) := word 32 (by decide)
  exact ⟨⟨level,bank.view.hi,by rw [cur];exact table,by rw [count];exact bank.view.size,
    bank.view.cap,bank.view.distinct,by rw [mask];exact bank.view.tracked,bank.view.known⟩,
    by rw [cur];exact bank.atPtr,bank.sz,bank.apart,low⟩

theorem afterDebit (original : Original D s ctx m ip r keyPtr ac)
    (outcome : LaneCashReleased.Output s t ctx x (money ac))
    (write : LaneCashDebit.Effect t u m ip ac plan)
    (bank : Bank D s ctx rows steps) (h : Window D rows) : Bank D u ctx rows steps := by
  obtain ⟨lo,start,mid,key,last,endAt⟩ := original.bounds
  have dep := outcome.level
  have below := original.below
  apply carry h bank
  have frame (j : Ptr) (away : j.toNat < m.toNat ∨ r.toNat ≤ j.toNat) : u.mem j = t.mem j :=
    write.accounts.frame j (by rw [ms original.shape];unfold inSpanNat;omega)
      (by rw [ps original.shape];unfold inSpanNat;omega)
  refine ⟨by rw [write.level];omega,?_,?_⟩
  · intro j ge
    exact (frame j (by omega)).trans (LaneCashProvision.fixed original outcome j (by omega))
  · intro j ge lt
    exact (frame j (by omega)).trans
      (outcome.keep j (by omega) (by omega) (by omega) (by omega) (by omega))

end Program.LaneCashCarry
