import CollectLedger
import Venue.Cross

namespace Program.CollectFunding
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectLedger CashEntry

/-! Relate repeated ledger writes to the single vault allocation in
the host. The margin cash word itself is written after the account check. -/
structure Allocation (s : SvmState) (l : Ptr) (f : Custody.State) (paid : Nat) : Prop where
  active : (s.readU64 (l+44)).toNat + billed paid = f.active.toNat
  fees : s.readU64 (l+52) = f.fees
  settlement : (s.readU64 (l+60)).toNat = f.settlement.toNat + billed paid

variable {s t : SvmState} {l : Ptr} {paid total d : Nat} {f : Custody.State}

theorem next (a : Allocation s l f paid) (b : Shift s t l (delta paid d)) :
    Allocation t l f (paid+d) := by
  have := monotone (Nat.le_add_right paid d)
  obtain ⟨active,fees,settlement⟩ := a
  obtain ⟨ha,hf,hs,_⟩ := b
  unfold delta at ha hs
  exact ⟨by omega,hf.trans fees,by omega⟩

theorem enough (a : Allocation s l f paid) (h : Budget total paid d)
    (backed : Custody.backed f = true) (le : billed total ≤ f.cash.toNat) :
    Enough s l (delta paid d) := by
  have funds := (Custody.backed_iff _).mp backed
  simp only [Rivalt.Cash.ready,Custody.project,Rivalt.Cash.cap,Rivalt.Pilot.cap] at funds
  have limit := monotone h.bound
  obtain ⟨active,fees,settlement⟩ := a
  unfold Enough delta
  rw [fees]
  omega

theorem available {xs : List Row} {held amount a : Int} {ys : List Collection}
    (ok : plan f.cash.toNat held amount xs = some (a,ys)) :
    billed (debt xs).toNat ≤ f.cash.toNat ∧ a + billed (debt xs).toNat = f.cash.toNat := by
  have ha := (funded ok).1
  obtain ⟨_,hr,pos,_,_,_,_,eq,_⟩ := admission.mp ok
  have k := (whole (debt xs).toNat).1
  rw [Int.toNat_of_nonneg (nonnegative xs)] at k
  unfold billed
  omega

theorem final {before after : Balances} {a : Int}
    (host : Cross.collect before a = some after)
    (sum : a + billed total = (before.funds.cash.toNat : Int))
    (h : Allocation s l before.funds total) :
    s.readU64 (l+44) = after.funds.active ∧ s.readU64 (l+52) = after.funds.fees ∧
    s.readU64 (l+60) = after.funds.settlement := by
  obtain ⟨cash,fees,_,_,conserve,rest,back⟩ := Cross.collection_exact host
  have b := (Custody.backed_iff _).mp back
  have ready : Custody.backed before.funds = true := by
    simp [Cross.collect, guard, Option.bind_eq_some_iff] at host
    exact host.1.1
  have pre := (Custody.backed_iff _).mp ready
  simp only [Rivalt.Cash.ready,Custody.project] at b pre
  obtain ⟨ha,hf,hs⟩ := h
  exact ⟨UInt64.toNat_inj.mp (by omega),hf.trans fees.symm,UInt64.toNat_inj.mp (by omega)⟩

end Program.CollectFunding
