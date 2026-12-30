import BankSetupOutput

namespace Program.BankSignedTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open ObserveTerms ObserveFundHost
variable {n : Ptr} {ix : Bytes} {b k : UInt8} {e : Env} {r fund prev st : Raw}

structure Terms (ix : Bytes) (n : Ptr) (fund : Raw) : Prop where
  form : Form ix n
  valid : ObserveMakers.valid ix n.toNat
  parameters : field fund 42 (25+4*n.toNat) = ix.drop 8
  count : read fund.data 63 4 = n.toNat
  schedule : config fund = Epoch.schedule (fast ix == 1) (read ix 17 2)
  cap : FundConfig.Valid fund

theorem fromImage (form : Form ix n)
    (initial : BankSetupState.Initial e ix n r fund prev)
    (img : fund.data = ObserveFundHost.data m b ix n) : Terms ix n fund := by
  refine ⟨form,initial.terms,?_,initial.makers,initial.schedule,initial.cap⟩
  have width := form.size
  have len : (ix.drop 8).length = 25+4*n.toNat := by rw [List.length_drop];omega
  rw [field,img,ObserveFundHost.data,List.append_assoc,
    ← ObserveFundRecord.widthHeader m b false,List.drop_left,List.take_left' len]

theorem prefixEq (h : Terms ix n fund) {after : Raw}
    (prefixEq : after.data.take (offset fund) = fund.data.take (offset fund)) :
    Terms ix n after := by
  have count : read after.data 63 4 = read fund.data 63 4 :=
    BankIndexRow.fieldEq prefixEq (by unfold offset;omega)
  have button : read after.data 42 1 = read fund.data 42 1 :=
    BankIndexRow.fieldEq prefixEq (by unfold offset;omega)
  have lim : read after.data 51 2 = read fund.data 51 2 :=
    BankIndexRow.fieldEq prefixEq (by unfold offset;omega)
  have same : config after = config fund := by rw [config,config,byte,byte,button,lim]
  refine ⟨h.form,h.valid,?_,count.trans h.count,same.trans h.schedule,?_⟩
  · have sectionEq := congrArg (List.drop 42) prefixEq
    simp only [List.drop_take,offset,h.count] at sectionEq
    rw [show 67+4*n.toNat-42 = 25+4*n.toNat by omega] at sectionEq
    exact sectionEq.trans h.parameters
  · rw [FundConfig.Valid,same];exact h.cap

end Program.BankSignedTerms
