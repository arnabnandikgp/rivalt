import PlacementDivision
import PlacementFold

namespace Program.PlacementWords
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (Fits Stored value)
open WideValue (join)
open PlacementDivision (divide bump)
open CollectSequence (bind)
variable {s : SvmState} {p d : Ptr}

theorem parts (hi lo d : Ptr) (pos : 0 < d.toNat) (cap : d.toNat ≤ 10^12) :
    let qr := CollectQuotient.divide (hi%d) lo d
    join qr.1 (hi/d) = join lo hi / d.toNat ∧ qr.2.toNat = join lo hi % d.toNat := by
  intro qr
  have rem : (hi%d).toNat < d.toNat := by rw [UInt64.toNat_mod];exact Nat.mod_lt _ pos
  have pair := Prod.mk.inj (CollectQuotient.exactWords (hi%d) lo d rem cap)
  have eq : join lo hi = join lo (hi%d) + d.toNat * (2^64 * (hi/d).toNat) := by
    rw [join,join,UInt64.toNat_mod,UInt64.toNat_div,← Nat.mul_assoc d.toNat,
      Nat.mul_comm d.toNat, Nat.mul_assoc]
    have := Nat.div_add_mod hi.toNat d.toNat
    omega
  rw [eq,Nat.add_mul_div_left _ _ pos,Nat.add_mul_mod_self_left]
  exact ⟨congrArg (· + 2^64 * (hi/d).toNat) pair.1,pair.2⟩

theorem run (s : SvmState) (fit : Fits p) (pos : 0 < d.toNat) (cap : d.toNat ≤ 10^12) :
    ∃ r t, divide p d s = .ok r t ∧ r.toNat = value s p % d.toNat ∧
      Stored s t p (value s p / d.toNat) := by
  let hi := s.readU64 (p+8)
  let lo := s.readU64 p
  let qr := CollectQuotient.divide (hi%d) lo d
  obtain ⟨eq,mod⟩ := parts hi lo d pos cap
  obtain ⟨t,op,out⟩ := WideOperation.set s fit qr.1 (hi/d)
  refine ⟨qr.2,t,?_,mod,eq ▸ out⟩
  have done := bind op (fun _ => pure qr.2)
  simp only [divide,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  exact done

theorem carry (s : SvmState) (k : Ptr) (fit : Fits p) :
    WideOperation.Writes s (bump p k) p ((value s p + k.toNat) % 2^128) := by
  let hi := s.readU64 (p+8)
  let lo := s.readU64 p
  obtain ⟨t,op,out⟩ := WideOperation.set s fit (lo+k)
    (hi+0+(if lo+k < lo then 1 else 0))
  have unit : join k 0 = k.toNat := by
    rw [join,UInt64.toNat_zero,Nat.mul_zero,Nat.add_zero]
  rw [WideValue.add lo hi k 0,unit] at out
  refine ⟨t,?_,out⟩
  simp only [bump,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  rw [UInt64.add_zero] at op
  exact op

end Program.PlacementWords
