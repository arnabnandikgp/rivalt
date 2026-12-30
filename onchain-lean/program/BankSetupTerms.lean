import BankIndexReady

namespace Program.BankSetupTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open ObserveTerms ObserveFundHost
variable {n : Ptr} {ix : Bytes} {b k : UInt8} {e : Env} {r fund prev st : Raw}

theorem size (form : Form ix n) (lim : n.toNat ≤ 32) (m : Raw) (b : UInt8) :
    (ObserveFundHost.data m b ix n).length = 283 := by
  simp only [ObserveFundHost.data,List.length_append,ObserveFundRecord.widthHeader,
    List.length_drop,form.size,Creation.zeros,List.length_replicate]
  omega

theorem parameter {i w : Nat} (form : Form ix n)
    (img : fund.data = ObserveFundHost.data m b ix n) (fit : i+w ≤ 25+4*n.toNat) :
    read fund.data (42+i) w = read ix (8+i) w := by
  have len := form.size
  have size : (ix.drop 8).length = 25+4*n.toNat := by rw [List.length_drop];omega
  rw [img,ObserveFundHost.data,Wire.read,Wire.read,List.append_assoc,
    ← ObserveFundRecord.widthHeader m b false,List.drop_append,
    List.drop_eq_nil_of_le (by omega),List.nil_append,Nat.add_sub_cancel_left,
    List.drop_append_of_le_length (by omega),
    List.take_append_of_le_length (by rw [List.length_drop];omega),List.drop_drop]

theorem schedule (form : Form ix n) (img : fund.data = ObserveFundHost.data m b ix n) :
    config fund = Epoch.schedule (fast ix == 1) (read ix 17 2) := by
  have fastEq : read fund.data 42 1 = fast ix :=
    parameter (i := 0) (w := 1) form img (by omega)
  have capEq : read fund.data 51 2 = read ix 17 2 :=
    parameter (i := 9) (w := 2) form img (by omega)
  rw [config,byte,fastEq,capEq]
  have yes := form.compressed
  have cases : fast ix = 0 ∨ fast ix = 1 := by omega
  rcases cases with h | h <;> rw [h] <;> rfl

theorem count (form : Form ix n) (img : fund.data = ObserveFundHost.data m b ix n) :
    read fund.data 63 4 = n.toNat :=
  (parameter (i := 21) (w := 4) form img (by omega)).trans form.length

end Program.BankSetupTerms
