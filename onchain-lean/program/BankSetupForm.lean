import BankTermsHandoff
import ObserveRiskEntry

namespace Program.BankSetupForm
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankWire BankAuthority
variable {xs : List SerializedAccSpec} {ix : Bytes} {n : Ptr}

def Risk (len : Ptr) (ix : Bytes) :=
  len = 10 ∧ ix.take 8 = ObserveRisk.tag

def confidence (ix : Bytes) := UInt16.ofNat (read ix 8 2)

theorem risk (sz : ix.length = len.toNat) (sel : Risk len ix) :
    ix = ObserveRisk.ix (confidence ix) := by
  obtain ⟨rfl,head⟩ := sel
  have size : ix.length = 10 := sz
  have clip : (ix.drop 8).length = 2 := by rw [List.length_drop,size]
  have eq := Output.recover (ix.drop 8)
  rw [clip] at eq
  simp only [ObserveRisk.ix,confidence,Wire.read,List.take_of_length_le (Nat.le_of_eq clip),
    UInt16.toNat_ofNat',Nat.mod_eq_of_lt (show decode (ix.drop 8) < 2^16 from eq.1),eq.2,← head]
  exact (List.take_append_drop 8 ix).symm

def Funding (ix : Bytes) := ∃ n, ObserveTerms.Form ix n

theorem unique {k n : Ptr} (x : ObserveTerms.Form ix n) (y : ObserveTerms.Form ix k) :
    n = k := UInt64.toNat_inj.mp (x.length.symm.trans y.length)

theorem compressed (len : 33 ≤ ix.length) (im : BytesAt s p ix) :
    (s.readU8 (p+8)).toNat = ObserveTerms.fast ix := by
  have code := im.data 8 (by omega)
  have h8 : 8 < ix.length := by omega
  have eq : ((ix.drop 8).take 1) = [ix[8]] := by
    apply List.ext_getElem (by simp [List.length_take];omega)
    intro j h _
    have z : j = 0 := by simp at h;omega
    subst j
    simp
  rw [ObserveTerms.fast,Wire.read,eq]
  change (s.mem (p+UInt64.ofNat 8)).toNat = _
  rw [code]
  simp [decode]

end Program.BankSetupForm
