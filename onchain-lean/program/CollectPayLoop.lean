import CollectPayGroup

namespace Program.CollectPayLoop
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio WideMemory CollectLogSource CollectCredit CollectQuote CollectDistribution CollectCharge CollectLogFrame CollectLogged CollectProgress CollectSerialized CollectPayGroup

def later (ctx slot row l n off : Ptr) : SolanaM Unit := do
  if n > off then Collect.apply4 ctx slot row l (n-off)

theorem block (ctx slot row l n off : Ptr) :
    later ctx slot row l n off = CollectPayGroup.run ctx slot row l (min 4 (n.toNat-off.toNat)) := by
  unfold later
  split
  · rename_i lt
    rw [four,UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr
      (Nat.le_of_lt (UInt64.lt_iff_toNat_lt.mp lt)))]
  · rename_i no
    have := mt UInt64.lt_iff_toNat_lt.mpr no
    rw [show min 4 (n.toNat-off.toNat) = 0 by omega,CollectPayGroup.run]

def groups (ctx slot row l n : Ptr) : SolanaM Unit := do
  Collect.apply4 ctx slot row l n
  later ctx (slot+384) (row+320) l n 4
  later ctx (slot+768) (row+640) l n 8
  later ctx (slot+1152) (row+960) l n 12

theorem empty (ctx slot row l : Ptr) :
    CollectPayGroup.run ctx slot row l 0 = pure () := rfl

theorem all (ctx slot row l n : Ptr) (cap : n.toNat ≤ 16) :
    groups ctx slot row l n = CollectPayGroup.run ctx slot row l n.toNat := by
  simp only [groups,block,four,show (4 : Ptr).toNat = 4 by rfl,
    show (8 : Ptr).toNat = 8 by rfl,show (12 : Ptr).toNat = 12 by rfl]
  by_cases h : n.toNat ≤ 4
  · rw [show min 4 n.toNat = n.toNat by omega,
      show min 4 (n.toNat-4) = 0 by omega,show min 4 (n.toNat-8) = 0 by omega,
      show min 4 (n.toNat-12) = 0 by omega]
    simp only [empty,CreateInvoke.pureBind,CollectGroup.unit]
  rw [show min 4 n.toNat = 4 by omega]
  by_cases j : n.toNat ≤ 8
  · rw [show min 4 (n.toNat-4) = n.toNat-4 by omega,show min 4 (n.toNat-8) = 0 by omega,
      show min 4 (n.toNat-12) = 0 by omega,show n.toNat = 4 + (n.toNat-4) by omega]
    simp only [empty,CreateInvoke.pureBind,CollectGroup.unit,Nat.add_sub_cancel_left]
    exact (CollectPayGroup.append _ _ _ _ 4 _).symm
  rw [show min 4 (n.toNat-4) = 4 by omega]
  by_cases k : n.toNat ≤ 12
  · rw [show min 4 (n.toNat-8) = n.toNat-8 by omega,show min 4 (n.toNat-12) = 0 by omega]
    simp only [empty,CollectGroup.unit]
    conv => rhs;rw [show n.toNat = 8+(n.toNat-8) by omega,CollectPayGroup.append,
      show (8 : Nat) = 4+4 by rfl,CollectPayGroup.append,GovernRole.assoc]
    rfl
  rw [show min 4 (n.toNat-8) = 4 by omega,show min 4 (n.toNat-12) = n.toNat-12 by omega]
  conv => rhs;rw [show n.toNat = 12+(n.toNat-12) by omega,CollectPayGroup.append,
    show (12 : Nat) = 8+4 by rfl,CollectPayGroup.append,
    show (8 : Nat) = 4+4 by rfl,CollectPayGroup.append]
  simp only [GovernRole.assoc]
  rfl

theorem branch (q : Prop) [Decidable q] (x y : SolanaM Unit) (f : Unit → SolanaM Unit) :
    ((if q then x else y) >>= f) = (if q then (x >>= f) else (y >>= f)) := by
  split <;> rfl

theorem pay (ctx p l n available : Ptr) (cap : n.toNat ≤ 16) :
    CollectCross.pay ctx p l n available = (do
      CollectPayGroup.run ctx (p+154) (ctx+160) l n.toNat
      Collect.finish ctx
      storeU64 p 83 available) := by
  rw [← all _ _ _ _ _ cap]
  simp only [CollectCross.pay,groups,later,GovernRole.assoc,branch,CreateInvoke.pureBind]

end Program.CollectPayLoop
