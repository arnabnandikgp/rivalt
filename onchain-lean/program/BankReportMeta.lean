import BankReportGate

namespace Program.BankReportMeta
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankActivationClock FundReportInput FundReportOrder
variable {market state risk fund prev : Raw} {ix : Bytes} {st i clk : Ptr}
    (h : Inputs s mp st ap fp xp i clk market state risk fund prev ix c)

def expected (market state risk fund : Raw) (ix : Bytes) : Option Ptr :=
  letI : Decidable (Current market state risk) := by unfold Current;infer_instance
  letI : Decidable (Metadata risk fund ix) := by unfold Metadata;infer_instance
  if Current market state risk then
    if Metadata risk fund ix then none else some 6029
  else some 6018

include h in
theorem check :
    metadata mp st ap fp i (s.readU64 (ap+111)) s = response s (expected market state risk fund ix) := by
  letI : Decidable (Current market state risk) := by unfold Current;infer_instance
  letI : Decidable (Metadata risk fund ix) := by unfold Metadata;infer_instance
  have tested := FundReportInput.checked h s
  have r := h.data.risk
  have g := h.data.fund
  have nr := h.data.riskSize
  have ng := h.data.fundSize
  have ni := h.size
  have ns := h.stateSize
  have nm := h.marketSize
  have rev : s.readU64 (ap+169) = word risk 169 := OwnerRead.wordAt r 169 (by omega)
  have status : s.readU64 (st+42) = word state 42 := OwnerRead.wordAt h.status 42 (by omega)
  have seq : s.readU64 (ap+111) = word risk 111 := OwnerRead.wordAt r 111 (by omega)
  have feed : AccountImage.KeyAt s (ap+79) (key risk 79) := AccountImage.asKey r 79 (by omega)
  have off : pubkeyEq (ap+79) (mp+47) s = .ok (key risk 79 == key market 47) s :=
    same feed (AccountImage.asKey h.terms 47 (by omega))
  have oracle : pubkeyEq (i+48) (ap+79) s = .ok (key32 ix 48 == key32 risk.data 79) s :=
    same (source h.instruction 48 (by omega)) feed
  have digest : Create.nonzero (i+136) s = .ok (decide (Wire.read ix 136 32 ≠ 0)) s :=
    nonzero h.instruction 136 (by omega)
  have eq : key32 ix 48 = key32 risk.data 79 ↔ Wire.read ix 48 32 = Wire.read risk.data 79 32 := by
    rw [← BitVec.toNat_inj,recover,recover]
  let b := (s.readU64 (ap+169) == s.readU64 (st+42) && s.readU64 (ap+111) > 0 &&
    (key risk 79 == key market 47))
  have first : b = true ↔ Current market state risk := by
    simp [b,Current,rev,status,seq];grind
  unfold expected
  by_cases ready : b = true
  · have pass : SolanaM.require b 6018 s = .ok () s := (require_ok_iff ..).mpr ⟨ready,rfl⟩
    rw [ite_eq_left (first.mp ready)]
    rw [and_iff_right (first.mp ready)] at tested
    apply BankReportGate.single tested
    unfold b at pass
    simp only [metadata,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,off,pass,oracle,digest]
    exact ⟨_,rfl⟩
  · have fail : SolanaM.require b 6018 s = .err 6018 s := by
      simp only [SolanaM.require,ite_eq_right ready,SolanaM.fail]
    rw [ite_eq_right (mt first.mpr ready)]
    unfold b at fail
    simp only [metadata,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,off,fail];rfl

end Program.BankReportMeta
