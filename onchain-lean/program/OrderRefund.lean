import OrderAuthority

namespace Program.OrderRefund
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row Enough)
open AccountView (dataPtr ownerPtr)
open CollectSequence (bind)
variable {s : SvmState} {x y : Ptr} {a b : Row}

/-- The two word stores precede the clearing of the page owner, lamports and length. -/
def settle (s : SvmState) (x y total : Ptr) : SvmState :=
  let m := (s.writeU64 (x+72) total).writeU64 (dataPtr y) 0xffffffffffffffff
  {m with mem := memFillBytes m.mem (ownerPtr y) 0 48}

theorem capacity (v w : UInt64) :
    w ≤ 0xffffffffffffffff-v ↔ v.toNat + w.toNat < 2^64 := by
  have max : (0xffffffffffffffff : UInt64).toNat = 2^64-1 := rfl
  have : v.toNat < 2^64 := UInt64.toNat_lt v
  have below : v ≤ 0xffffffffffffffff := by rw [UInt64.le_iff_toNat_le,max];omega
  rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ below,max]
  omega

theorem credit (bal : s.readU64 (x+72) = a.funds)
    (value : s.readU64 (y+72) = b.funds) (nz : ownerPtr y ≠ 0) :
    OrderClose.refund x y s =
      if Enough a b then .ok () (settle s x y (a.funds+b.funds))
      else .err Err.arithmeticOverflow s := by
  have p : AccountView.lamports x s = .ok a.funds s := by
    rw [← bal];rfl
  have q : AccountView.lamports y s = .ok b.funds s := by
    rw [← value];rfl
  rw [OrderClose.refund,bind p,bind q]
  by_cases ok : Enough a b
  · rw [ite_eq_left ok,decide_eq_true ((capacity ..).mpr ok)]
    have zero := beq_eq_false_iff_ne.mpr nz
    let total := a.funds+b.funds
    let m := s.writeU64 (x+72) total
    let z := m.writeU64 (dataPtr y) 0xffffffffffffffff
    have ok1 : SolanaM.require true Err.arithmeticOverflow s = .ok () s := rfl
    have ok2 : AccountView.setLamports x total s = .ok () m := rfl
    have ok3 : storeU64 (dataPtr y) 0 0xffffffffffffffff m = .ok () z := by
      simp only [storeU64,UInt64.add_zero];rfl
    rw [bind ok1,bind ok2,bind ok3,memset,sysMemset,zero]
    rfl
  · rw [ite_eq_right ok,decide_eq_false (mt (capacity ..).mp ok)];rfl

theorem silent (x y : Ptr) : BankTrace.Silent (OrderClose.refund x y) := by
  unfold OrderClose.refund
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro _ s
  rw [memset,sysMemset]
  split <;> rfl

end Program.OrderRefund
