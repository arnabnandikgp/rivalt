import CollectPost

namespace Program.CollectQuote
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectDebit CollectCost CollectLedger CollectPost CollectFunding

/-! Layout after resolving the shard. The context precedes the
row. The ledger precedes the pool in the remaining accounts. -/
structure Layout (ctx r l p : Ptr) : Prop where
  row : ctx.toNat+160 ≤ r.toNat
  ledger : r.toNat+80 ≤ l.toNat
  pool : l.toNat+68 ≤ p.toNat
  fits : p.toNat+88 ≤ 2^64

structure Inputs (s : SvmState) (ctx r l : Ptr) (total paid d : Nat)
    (f : Custody.State) : Prop where
  due : value s (r+48) = d
  sum : value s (ctx+80) = total
  prev : Paid s ctx paid
  alloc : Allocation s l f paid
  backed : Custody.backed f = true
  cash : billed total ≤ f.cash.toNat
  bounds : Budget total paid d
  pos : 0 < d

variable {s t u : SvmState} {ctx r l p : Ptr} {total paid d : Nat} {f : Custody.State}

theorem account (room : Layout ctx r l p) (h : Inputs s ctx r l total paid d f)
    (costs : Priced s t ctx r total paid d) :
    Allocation t l f paid := by
  obtain ⟨a,b,c,e⟩ := room
  have keep (i : Ptr) (le : i.toNat ≤ 60) : t.readU64 (l+i) = s.readU64 (l+i) := by
    have z : (l+i).toNat = l.toNat+i.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => costs.keep j (by omega) (by omega))
  obtain ⟨x,y,z⟩ := h.alloc
  exact ⟨by rw [keep 44 (by decide),x],(keep 52 (by decide)).trans y,by rw [keep 60 (by decide),z]⟩

def atoms (paid d : Nat) := UInt64.ofNat (delta paid d)

theorem amount (h : Budget total paid d) : (atoms paid d).toNat = delta paid d := by
  have lt := h.limits.2.2.1
  exact Nat.mod_eq_of_lt (by unfold delta;omega : delta paid d < 2^64)

theorem price (room : Layout ctx r l p) (h : Inputs s ctx r l total paid d f) :
    ∃ t u, cost ctx r s = .ok (atoms paid d) t ∧ move l (atoms paid d) t = .ok () u ∧
      Priced s t ctx r total paid d ∧ Shift t u l (delta paid d) ∧ Allocation u l f (paid+d) := by
  have a := room.ledger
  have b := room.pool
  have c := room.fits
  obtain ⟨t,first,priced⟩ := CollectCost.step room.row (by omega) h.bounds h.pos h.sum h.prev h.due
  have old := account room h priced
  have yes := enough old h.bounds h.backed h.cash
  rw [← amount h.bounds] at yes
  obtain ⟨u,second,moved⟩ := CollectLedger.step (by omega) yes
  rw [amount h.bounds] at moved
  exact ⟨t,u,first,second,priced,moved,CollectFunding.next old moved⟩

end Program.CollectQuote
