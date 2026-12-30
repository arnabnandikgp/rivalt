import ObserveProof
import GovernRisk

namespace Program.ObservePrice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage

/-! Reconstruct the two 128-bit oracle fields before comparing them
with the 64-bit price limit and confidence quotient. -/

theorem append (xs ys : Bytes) :
    decode (xs ++ ys) = decode xs + 256^xs.length * decode ys := by
  induction xs with
  | nil => simp [decode]
  | cons x xs ih =>
    rw [List.cons_append,decode,ih,decode,List.length_cons,Nat.pow_succ,Nat.mul_add,
      Nat.mul_comm (256^xs.length) 256,Nat.mul_assoc 256 (256^xs.length),Nat.add_assoc]

theorem wide {s : SvmState} {p : Ptr} {xs : Bytes}
    (im : BytesAt s p xs) (i : Nat) (fit : i+16 ≤ xs.length) :
    Wire.read xs i 16 = (s.readU64 (p+UInt64.ofNat i)).toNat +
      2^64 * (s.readU64 (p+UInt64.ofNat (i+8))).toNat := by
  rw [read64 im i (by omega),read64 im (i+8) (by omega)]
  simp only [Wire.read]
  rw [show 16 = 8+8 by rfl,List.take_add,append,List.drop_drop,
    show ((xs.drop i).take 8).length = 8 by simp;omega]

theorem positive (lo hi : UInt64) :
    let n : Nat := lo.toNat + 2^64 * hi.toNat
    let price : Int := if 2*n < 256^16 then (n : Int) else (n : Int) - 256^16
    (hi = 0 ∧ 0 < lo ∧ lo ≤ 1000000000000000) ↔ (0 < price ∧ price ≤ 10^15) := by
  have x := lo.toNat_lt
  have y := hi.toNat_lt
  simp only [← UInt64.toNat_inj,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    UInt64.toNat_zero,show (1000000000000000:UInt64).toNat = 10^15 by rfl]
  omega

def Allowed (a f : Raw) :=
  let price := RiskWire.signed f.data 54 16
  0 < price ∧ price ≤ 10^15 ∧
    Wire.read f.data 70 16 * 10000 ≤ price.toNat * Wire.read a.data 167 2

theorem numeric {s : SvmState} {p q : Ptr} {a f : Raw}
    (im : BytesAt s p f.data) (snap : BytesAt s q a.data)
    (fs : f.data.length = 102) (sz : a.data.length = 243) :
    (s.readU64 (p+62) = 0 ∧ 0 < s.readU64 (p+54) ∧ s.readU64 (p+54) ≤ 1000000000000000 ∧
      (s.readU64 (p+78) == 0 && s.readU64 (p+70) ≤ Observe.confidenceLimit
        (s.readU64 (p+54)) (s.readU16 (q+167))) = true) ↔ Allowed a f := by
  let price := s.readU64 (p+54)
  let hi := s.readU64 (p+62)
  have value : Wire.read f.data 54 16 = price.toNat + 2^64 * hi.toNat := wide im 54 (by omega)
  have conf : Wire.read f.data 70 16 =
      (s.readU64 (p+70)).toNat + 2^64 * (s.readU64 (p+78)).toNat := wide im 70 (by omega)
  have cap : (s.readU16 (q+167)).toNat = Wire.read a.data 167 2 := OwnerRead.read16 snap 167 (by omega)
  have ok : (hi = 0 ∧ 0 < price ∧ price ≤ 1000000000000000) ↔
      (0 < RiskWire.signed f.data 54 16 ∧ RiskWire.signed f.data 54 16 ≤ 10^15) := by
    rw [RiskWire.signed,value]
    exact positive _ _
  have result (h : hi = 0 ∧ 0 < price ∧ price ≤ 1000000000000000) :=
    ObserveProof.confidence price (s.readU64 (p+70)) (s.readU64 (p+78)) (s.readU16 (q+167))
      (UInt64.le_iff_toNat_le.mp h.2.2)
  have val (h : hi = 0) : (RiskWire.signed f.data 54 16).toNat = price.toNat := by
    have := price.toNat_lt
    rw [RiskWire.signed,value,h,UInt64.toNat_zero]
    omega
  constructor
  · rintro ⟨z,pos,bound,h⟩
    have yes := ok.mp ⟨z,pos,bound⟩
    refine ⟨yes.1,yes.2,?_⟩
    rw [val z,conf,← cap]
    exact (result ⟨z,pos,bound⟩).mp h
  · rintro ⟨pos,bound,h⟩
    have yes := ok.mpr ⟨pos,bound⟩
    rw [val yes.1,conf,← cap] at h
    exact ⟨yes.1,yes.2.1,yes.2.2,(result yes).mpr h⟩

def check (m a p : Ptr) : SolanaM Unit := do
  let price ← loadU64 p 54
  let seq ← loadU64 p 46
  SolanaM.require ((← loadU8 p 8) == 1 && seq > 0 && (← loadU32 p 42) == (← loadU32 m 42) &&
    (← loadU64 p 62) == 0 && price > 0 && price <= 1000000000000000) 6016
  let limit := Observe.confidenceLimit price (← loadU16 a 167)
  SolanaM.require ((← loadU64 p 78) == 0 && (← loadU64 p 70) <= limit) 6017

def Valid (m a f : Raw) := byte f 8 = 1 ∧ 0 < word f 46 ∧ field f 42 4 = field m 42 4 ∧ Allowed a f

theorem id {s : SvmState} {p q : Ptr} {f m : Raw}
    (im : BytesAt s p f.data) (market : BytesAt s q m.data)
    (fs : f.data.length = 102) (ms : m.data.length = 83) :
    s.readU32 (p+42) = s.readU32 (q+42) ↔ field f 42 4 = field m 42 4 := by
  have r : (s.readU32 (p+42)).toNat = Wire.read f.data 42 4 := read32 im 42 (by omega)
  have j : (s.readU32 (q+42)).toNat = Wire.read m.data 42 4 := read32 market 42 (by omega)
  rw [← UInt32.toNat_inj,r,j]
  change decode (field f 42 4) = decode (field m 42 4) ↔ _
  have x := (Output.recover (field f 42 4)).2
  have y := (Output.recover (field m 42 4)).2
  rw [show (field f 42 4).length = 4 by simp [field,fs]] at x
  rw [show (field m 42 4).length = 4 by simp [field,ms]] at y
  exact ⟨fun h => x.symm.trans ((congrArg (encode 4) h).trans y),congrArg decode⟩

theorem checked {s : SvmState} {p q mp : Ptr} {a f m : Raw}
    (im : BytesAt s p f.data) (snap : BytesAt s q a.data) (market : BytesAt s mp m.data)
    (fs : f.data.length = 102) (sz : a.data.length = 243) (ms : m.data.length = 83) (t : SvmState) :
    check mp q p s = .ok () t ↔ Valid m a f ∧ t = s := by
  have flag : s.readU8 (p+8) = byte f 8 := AccountImage.asByte im 8 (by omega)
  have seq : s.readU64 (p+46) = word f 46 := OwnerRead.wordAt im 46 (by omega)
  have index := id im market fs ms
  let first := byte f 8 = 1 ∧ 0 < word f 46 ∧ field f 42 4 = field m 42 4 ∧
    s.readU64 (p+62) = 0 ∧ 0 < s.readU64 (p+54) ∧ s.readU64 (p+54) ≤ 1000000000000000
  have claim := numeric im snap fs sz
  rw [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at claim
  simp only [check,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU32,rawLoadU32,loadU16,rawLoadU16,
    loadU8,rawLoadU8,flag,seq,SolanaM.require,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    gt_iff_lt,index,and_assoc,Valid,← claim]
  by_cases ok : first
  · unfold first at ok
    rw [ite_eq_left ok]
    simp only [SolanaM.pure]
    split <;> simp only [SolanaM.pure,SolanaM.fail,SvmStep.ok.injEq,reduceCtorEq] <;> grind
  · unfold first at ok
    rw [ite_eq_right ok]
    simp only [SolanaM.fail,reduceCtorEq]
    grind

end Program.ObservePrice
