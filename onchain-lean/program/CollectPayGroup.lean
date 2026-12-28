import CollectApply

namespace Program.CollectPayGroup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio WideMemory CollectLogSource CollectCredit CollectQuote CollectDistribution CollectCharge CollectLogFrame CollectLogged CollectProgress CollectSerialized

/-! Replace the four unrolled payments with the first min(n,4)
sequential steps. Equality includes the exact failing prefix. -/
def run (ctx slot row l : Ptr) : Nat → SolanaM Unit
  | 0 => pure ()
  | n+1 => do
    Collect.applyRow ctx slot row l
    run ctx (slot+96) (row+80) l n

theorem four (ctx slot row l n : Ptr) :
    Collect.apply4 ctx slot row l n = run ctx slot row l (min 4 n.toNat) := by
  have n0 : (0 : Ptr).toNat = 0 := rfl
  have n1 : (1 : Ptr).toNat = 1 := rfl
  have n2 : (2 : Ptr).toNat = 2 := rfl
  have n3 : (3 : Ptr).toNat = 3 := rfl
  simp only [Collect.apply4,beq_iff_eq,← UInt64.toNat_inj,n0,n1,n2,n3]
  by_cases h0 : n.toNat = 0
  · simp only [h0,ite_true,show min 4 0 = 0 by decide,run]
  by_cases h1 : n.toNat = 1
  · simp only [ite_eq_right h0,ite_eq_left h1,show min 4 n.toNat = 1 by omega,run]
  by_cases h2 : n.toNat = 2
  · simp only [ite_eq_right h0,ite_eq_right h1,ite_eq_left h2,show min 4 n.toNat = 2 by omega,run]
  by_cases h3 : n.toNat = 3
  · simp only [ite_eq_right h0,ite_eq_right h1,ite_eq_right h2,ite_eq_left h3,
      show min 4 n.toNat = 3 by omega,run,UInt64.add_assoc]
    rfl
  simp only [ite_eq_right h0,ite_eq_right h1,ite_eq_right h2,ite_eq_right h3,
    show min 4 n.toNat = 4 by omega,run,CollectGroup.unit,UInt64.add_assoc]
  rfl

theorem append (ctx slot row l : Ptr) (n k : Nat) :
    run ctx slot row l (n+k) = (run ctx slot row l n >>= fun _ =>
      run ctx (slot+UInt64.ofNat (96*n)) (row+UInt64.ofNat (80*n)) l k) := by
  induction n generalizing slot row with
  | zero => simp only [Nat.zero_add,Nat.mul_zero,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,run,CreateInvoke.pureBind]
  | succ n ih =>
    rw [Nat.succ_add,run,run,ih,GovernRole.assoc]
    simp only [Nat.mul_succ,UInt64.ofNat_add,UInt64.add_assoc]
    rw [UInt64.add_comm (UInt64.ofNat (96*n)),UInt64.add_comm (UInt64.ofNat (80*n))]
    rfl

end Program.CollectPayGroup
