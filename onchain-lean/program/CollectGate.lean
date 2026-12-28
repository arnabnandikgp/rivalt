import CollectBefore

namespace Program.CollectGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix
open ObserveTime
open CollectReset
open CashAccountsRead
open CollectAllocate
open CollectBoot CollectBudgetPass CollectBefore

/-! Exact boundary before the first apply4. The budget checks are
independent of the settlement shards, writes and attempted events. -/
def scan (b : Book) (amount : Ptr) : SolanaM Ptr := do
  let count := UInt64.ofNat (positions b)
  CollectCross.check b.p count
  CollectBudgetPass.first b.ctx b.p amount count

def approved (b : Book) (amount : Ptr) :=
  CollectCross.CrossMargin b.m ∧
    ∃ rows a payments, Allowed b (positions b) amount rows a payments

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {p : Slots} {amount count available : Ptr} {u : SvmState}

theorem agrees (h : Occupied s p b count)
    (init : Initial b t (UInt64.ofNat (positions b)).toNat) (amount : Ptr) :
    (∃ a y, scan b amount t = .ok a y) ↔ approved b amount := by
  constructor
  · rintro ⟨a,y,hit⟩
    rw [scan,bind_ok_iff] at hit
    obtain ⟨_,v,mode,budget⟩ := hit
    obtain ⟨active,rfl⟩ := (CollectCross.checked init v).mp mode
    obtain ⟨rs,balance,paid,ok,_⟩ := CollectBudgetPass.committed init budget
    rw [CollectBefore.size h.inputs] at ok
    exact ⟨active,rs,balance,paid,ok⟩
  · rintro ⟨active,rs,balance,paid,ok⟩
    have eq := CollectBefore.size h.inputs
    have valid : Allowed b (UInt64.ofNat (positions b)).toNat amount rs balance paid := by rwa [eq]
    obtain ⟨y,pass,_⟩ := CollectBudgetPass.complete init valid
    exact ⟨_,y,(bind_ok_iff ..).mpr ⟨(),_,(CollectCross.checked init t).mpr ⟨active,rfl⟩,pass⟩⟩

theorem result (h : Occupied s p b count)
    (start : Started s t p b) (init : Initial b t (UInt64.ofNat (positions b)).toNat)
    (op : scan b amount t = .ok available u) :
    ∃ rs balance paid, Before s t u p b amount rs balance paid ∧
      available = UInt64.ofNat balance.toNat := by
  rw [scan,bind_ok_iff] at op
  obtain ⟨_,v,mode,budget⟩ := op
  obtain ⟨active,rfl⟩ := (CollectCross.checked init v).mp mode
  obtain ⟨rs,balance,paid,ok,eq,mem⟩ := CollectBudgetPass.committed init budget
  rw [CollectBefore.size h.inputs] at ok mem
  exact ⟨_,_,_,⟨start,active,ok,mem⟩,eq⟩

theorem boundary (h : Occupied s p b count) (amount : Ptr) :
    ∃ t, Started s t p b ∧
      CashRoute.portfolio p amount count s = (scan b amount >>=
        CollectCross.pay b.ctx b.p (AccountView.dataPtr p.l) (UInt64.ofNat (positions b))) t ∧
      ((∃ a y, scan b amount t = .ok a y) ↔ approved b amount) ∧
      ∀ a u, scan b amount t = .ok a u →
        ∃ rs balance paid, Before s t u p b amount rs balance paid ∧
          a = UInt64.ofNat balance.toNat := by
  obtain ⟨t,eq,start,init⟩ := CollectBefore.entry h amount
  refine ⟨t,start,?_,agrees h init amount,fun _ _ op => result h start init op⟩
  rw [eq,CollectCross.split,scan,GovernRole.assoc]

theorem refused (h : Occupied s p b count) (denied : ¬ approved b amount)
    (y : SvmState) : CashRoute.portfolio p amount count s ≠ .ok () y := by
  intro op
  obtain ⟨rs,a,paid,t,u,pre,_⟩ := CollectBefore.committed h op
  exact denied ⟨pre.2.1,rs,a,paid,pre.2.2.1⟩

end Program.CollectGate
