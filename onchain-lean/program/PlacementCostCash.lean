import PlacementCostModel

namespace Program.PlacementCostCash
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementCost (fund)
open PlacementCostBound (amount Bounds)
open CollectSequence (bind)
variable {s t : SvmState} {p qty mark limit rate cash prior risk fee total : Ptr} {buy : Bool}

abbrev Enough (cash prior risk fee : Nat) :=
  cash ≤ 1000000000000000 ∧ fee > 0 ∧ prior+risk+fee ≤ cash

theorem test :
    (cash <= 1000000000000000 && prior <= cash && fee > 0 && fee <= cash-prior &&
      risk <= cash-prior-fee) = true ↔ Enough cash.toNat prior.toNat risk.toNat fee.toNat := by
  simp only [Enough,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,gt_iff_lt,
    UInt64.lt_iff_toNat_lt,show (0:Ptr).toNat = 0 by rfl,
    show (1000000000000000:Ptr).toNat = 1000000000000000 by rfl]
  constructor
  · rintro ⟨⟨⟨⟨a,b⟩,c⟩,d⟩,e⟩
    rw [u64_sub_toNat_noWrap d,u64_sub_toNat_noWrap b] at e
    rw [u64_sub_toNat_noWrap b] at d
    omega
  · rintro ⟨a,b,c⟩
    have first : prior.toNat ≤ cash.toNat := by omega
    have second : fee.toNat ≤ (cash-prior).toNat := by rw [u64_sub_toNat_noWrap first];omega
    exact ⟨⟨⟨⟨a,first⟩,b⟩,second⟩,by rw [u64_sub_toNat_noWrap second,u64_sub_toNat_noWrap first];omega⟩

theorem run (s : SvmState) (cash prior risk fee : Ptr) :
    fund cash prior risk fee s =
      if Enough cash.toNat prior.toNat risk.toNat fee.toNat then
        .ok (UInt64.ofNat (prior.toNat+risk.toNat+fee.toNat)) s else .err 6012 s := by
  simp only [fund,Bind.bind,SolanaM.bind,SolanaM.require,test,Pure.pure,SolanaM.pure]
  by_cases has : Enough cash.toNat prior.toNat risk.toNat fee.toNat
  · rw [ite_eq_left has,ite_eq_left has,UInt64.ofNat_add,UInt64.ofNat_add,
      UInt64.ofNat_toNat,UInt64.ofNat_toNat,UInt64.ofNat_toNat]
    rfl
  · rw [ite_eq_right has,ite_eq_right has];rfl

def measure (p qty mark limit rate cash prior fee : Ptr) (buy : Bool) : SolanaM Ptr := do
  let charged ← PlacementCost.cost p qty mark limit rate buy
  fund cash prior charged fee

theorem measured (fit : WideMemory.Fits p)
    (ok : Bounds qty.toNat mark.toNat limit.toNat rate.toNat) :
    let cost := amount qty.toNat mark.toNat limit.toNat rate.toNat buy
    ∃ t, WideMemory.Stored s t p
        (PlacementCostBound.slippage qty.toNat mark.toNat limit.toNat buy) ∧
      measure p qty mark limit rate cash prior fee buy s =
        if Enough cash.toNat prior.toNat cost fee.toNat then
          .ok (UInt64.ofNat (prior.toNat+cost+fee.toNat)) t else .err 6012 t := by
  obtain ⟨v,t,calculated,eq,out⟩ := PlacementCostBound.result fit ok s buy
  refine ⟨t,out,?_⟩
  rw [measure,bind calculated,run,eq]

end Program.PlacementCostCash
