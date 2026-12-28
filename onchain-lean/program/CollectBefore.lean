import CollectBoot

namespace Program.CollectBefore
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
open CollectBoot CollectBudgetPass

/-! The post-admission branch with a nonempty portfolio. The
reference and source agree on which requests reach payment.
Effects after that boundary belong to the second pass. -/
def positions (b : Book) := Wire.read b.m.data 150 4

structure Occupied (s : SvmState) (p : Slots) (b : Book) (count : Ptr) : Prop where
  inputs : Inputs s p b count
  session : word b.m (154+96*positions b) = 0
  occupied : ¬ CashDecoded.Clear b.m
  maps : ∀ t, Started s t p b → ∀ i < positions b, ∀ u, Built b t i u →
    Mapping u b.ctx b.p b.c b.m b.xs b.dir i (b.keys i)

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {p : Slots} {amount count : Ptr} {a : Int} {payments : List Collection}

theorem size (h : Inputs s p b count) :
    (UInt64.ofNat (positions b)).toNat = positions b := by
  have cap : positions b ≤ 16 := h.cap
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]

theorem entry (h : Occupied s p b count) (amount : Ptr) :
    let n := UInt64.ofNat (positions b)
    ∃ t, CashRoute.portfolio p amount count s =
        Collect.cross b.ctx b.p (AccountView.dataPtr p.l) amount n t ∧
      Started s t p b ∧ Initial b t n.toNat := by
  intro n
  have data := h.inputs
  have im : OwnerProof.MarginImage s (AccountView.dataPtr p.m) b.m := by
    rw [← data.marginPtr]
    exact OwnerRead.margin data.margin data.size data.cap
  rw [branch im h.session h.occupied]
  obtain ⟨t,op,init⟩ := opened data amount n
  have bound := data.low
  have room := data.space
  have depth := init.frame.level
  have pos : b.ctx.toNat+1440 = s.stackSp.toNat := by
    rw [data.ctx];exact CollectAllocate.position (by omega)
  refine ⟨t,op,init,?_⟩
  rw [show n.toNat = positions b from size data]
  unfold positions
  exact ⟨init.site,init.empty.sums,data.cap,by omega,by omega,h.maps t init⟩

def Before (s t u : SvmState) (p : Slots) (b : Book) (amount : Ptr)
    (rows : List Row) (a : Int) (payments : List Collection) :=
  Started s t p b ∧ CollectCross.CrossMargin b.m ∧
  Allowed b (positions b) amount rows a payments ∧ Memory b t u (positions b) rows

theorem committed (h : Occupied s p b count) (op : CashRoute.portfolio p amount count s = .ok () y) :
    ∃ rows a payments t u, Before s t u p b amount rows a payments ∧
      CollectCross.pay b.ctx b.p (AccountView.dataPtr p.l) (UInt64.ofNat (positions b))
        (UInt64.ofNat a.toNat) u = .ok () y := by
  obtain ⟨t,eq,start,init⟩ := entry h amount
  rw [eq] at op
  obtain ⟨mode,rs,balance,paid,u,ok,mem,pass⟩ := CollectCross.committed init op
  rw [size h.inputs] at ok mem
  exact ⟨rs,balance,paid,t,u,⟨start,mode,ok,mem⟩,pass⟩

theorem complete (h : Occupied s p b count) (mode : CollectCross.CrossMargin b.m)
    (ok : Allowed b (positions b) amount rows a payments)
    (finish : ∀ t u, Before s t u p b amount rows a payments →
      ∃ y, CollectCross.pay b.ctx b.p (AccountView.dataPtr p.l) (UInt64.ofNat (positions b))
        (UInt64.ofNat a.toNat) u = .ok () y) :
    ∃ y, CashRoute.portfolio p amount count s = .ok () y := by
  obtain ⟨t,eq,start,init⟩ := entry h amount
  rw [eq]
  have allowed : Allowed b (UInt64.ofNat (positions b)).toNat amount rows a payments := by
    rwa [size h.inputs]
  apply CollectCross.complete init mode allowed
  intro u mem
  rw [size h.inputs] at mem
  exact finish t u ⟨start,mode,ok,mem⟩

end Program.CollectBefore
