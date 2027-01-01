import MarketReservesRule
import ActivateReserves

namespace Program.MarketReservesEmpty
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open MarketReservesRule
open Governance (asBytes)
variable {b : Bundle} {rt : StartRule.Runtime}

/-- These are SPL balances and protocol subaccounts. None of the rent
lamports belongs in a collateral, fee, insurance or settlement balance. -/
structure Empty (o : Bundle) : Prop where
  separate : [o.vault.raw.account.key,o.ins.raw.account.key,
    o.fees.raw.account.key,o.pool.raw.account.key].Nodup
  amount : word o.vault.raw 64 = 0
  funding : word o.ins.raw 76 = 0
  insuranceSeq : word o.ins.raw 84 = 1
  feeShard : Wire.read o.fees.raw.data 42 2 = 0
  protocolAtoms : word o.fees.raw 44 = 0
  insuranceAtoms : word o.fees.raw 52 = 0
  carry : byte o.fees.raw 60 = 0
  feeSeq : word o.fees.raw 61 = 1
  poolShard : Wire.read o.pool.raw.data 46 2 = 0
  available : Wire.read o.pool.raw.data 48 16 = 0
  dust : Wire.read o.pool.raw.data 64 16 = 0
  poolSeq : word o.pool.raw 80 = 0

theorem shards (diff : distinct b) :
    [b.vault.raw.account.key,b.ins.raw.account.key,
      b.fees.raw.account.key,b.pool.raw.account.key].Nodup := by
  have h := diff.1
  simp only [fixed,List.map_cons,List.map_nil,List.nodup_cons] at h
  have tail := h.2.2.2.2.2
  simp only [List.nodup_cons,List.mem_cons,List.not_mem_nil,List.nodup_nil] at tail ⊢
  grind only

theorem empty (diff : distinct b) (hdr : header rt b) (k : Bumps) : Empty (result rt b k) := by
  have len : 83 ≤ b.market.raw.data.length := hdr.2.2.2.2.1.2.2.1
  have four : (mid b).length = 4 := by
    simp only [mid,Governance.field,List.length_take,List.length_drop]
    omega
  have v : (vault b).drop 64 = Creation.zeros 44 ++ [1] ++ Creation.zeros 56 := by
    rw [vault,CreateDomainHost.physical,List.append_assoc _ (Creation.zeros 44),
      List.append_assoc _ _ (Creation.zeros 56),List.drop_left' (by simp [asBytes,width])]
  have i : (insurance b k).drop 76 = Creation.zeros 8 ++ encode 8 1 := by
    rw [insurance,List.append_assoc _ (Creation.zeros 8),List.drop_left' (by simp [asBytes,width])]
  have f : (fees b k).drop 42 = Creation.zeros 19 ++ encode 8 1 := by
    rw [fees,List.append_assoc _ (Creation.zeros 19),List.drop_left' (by simp [asBytes,width])]
  have p : (settlement b k).drop 46 = Creation.zeros 42 := by
    rw [settlement,List.drop_left' (by simp [asBytes,width,four])]
  have insTail (n : Nat) : (insurance b k).drop (76+n) = (Creation.zeros 8 ++ encode 8 1).drop n := by
    rw [← List.drop_drop,i]
  have feeTail (n : Nat) : (fees b k).drop (42+n) = (Creation.zeros 19 ++ encode 8 1).drop n := by
    rw [← List.drop_drop,f]
  have poolTail (n : Nat) : (settlement b k).drop (46+n) = (Creation.zeros 42).drop n := by
    rw [← List.drop_drop,p]
  have x : UInt64.ofNat (Wire.read (vault b) 64 8) = 0 := by
    rw [Wire.read,v];rfl
  have y : UInt64.ofNat (Wire.read (insurance b k) 76 8) = 0 ∧
      UInt64.ofNat (Wire.read (insurance b k) 84 8) = 1 := by
    unfold Wire.read
    rw [i,insTail 8];decide
  have z : Wire.read (fees b k) 42 2 = 0 ∧ UInt64.ofNat (Wire.read (fees b k) 44 8) = 0 ∧
      UInt64.ofNat (Wire.read (fees b k) 52 8) = 0 ∧ UInt8.ofNat (Wire.read (fees b k) 60 1) = 0 ∧
      UInt64.ofNat (Wire.read (fees b k) 61 8) = 1 := by
    unfold Wire.read
    rw [f,feeTail 2,feeTail 10,feeTail 18,feeTail 19];decide
  have w : Wire.read (settlement b k) 46 2 = 0 ∧ Wire.read (settlement b k) 48 16 = 0 ∧
      Wire.read (settlement b k) 64 16 = 0 ∧ UInt64.ofNat (Wire.read (settlement b k) 80 8) = 0 := by
    unfold Wire.read
    rw [p,poolTail 2,poolTail 18,poolTail 34];decide
  exact ⟨shards diff,x,y.1,y.2,z.1,z.2.1,z.2.2.1,z.2.2.2.1,z.2.2.2.2,
    w.1,w.2.1,w.2.2.1,w.2.2.2⟩

theorem unfunded {o : Bundle} (h : Empty o) (env : Governance.Env) :
    ¬ ActivateInsurance.Ready env o.market.raw o.ins.raw := by
  intro ok
  have positive := ok.2.2
  rw [h.funding] at positive
  exact (by decide : ¬ (0 : UInt64) < 0) positive

end Program.MarketReservesEmpty
