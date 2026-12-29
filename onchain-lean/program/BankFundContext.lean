import BankEpochReset

namespace Program.BankFundContext
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundingWire FundFinalAdmission FundFinalRoute
open BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len size code mp ap fp xp old : Ptr}
    {xs ys : List SerializedAccSpec} {e e' : Env} {keys keys' : Nat → Key}
    {m a f x : Raw} {c : RiskWire.Clock} {requested : Nat}

def context (a f x : Raw) : Option Ptr :=
  if word x 42 = word a 197 then
    if (config f).seconds ≤ int a 205 8 ∧ (int a 181 16).natAbs ≤ 10^21 then none else some 6010
  else some 6031

theorem check (im : FundContext.Images s ap fp xp a f x) :
    Fund.context ap fp xp s = response s (context a f x) := by
  have left : s.readU64 (xp+42) = word x 42 := OwnerRead.wordAt im.acc 42 (by rw [im.accSize];decide)
  have right : s.readU64 (ap+197) = word a 197 := OwnerRead.wordAt im.risk 197 (by rw [im.riskSize];decide)
  have sec := FundContext.seconds im.fund im.fundSize
  have lim := FundSigned.bounded s (ap+181)
  have eq : FundSigned.signed (WideMemory.value s (ap+181)) = int a 181 16 :=
    FundSigned.decode im.risk 181 (by rw [im.riskSize];decide)
  rw [eq] at lim
  have endTime := FundContext.deadline (FundContext.stop s ap) (FundContext.period f)
  rw [(FundContext.profile f).1,im.stopTime] at endTime
  unfold FundContext.stop at endTime
  simp only [Fund.context,Bind.bind,SolanaM.bind,SolanaM.require,loadU64,rawLoadU64,
    left,right,beq_iff_eq,context]
  by_cases matchEpoch : word x 42 = word a 197
  · simp only [matchEpoch,ite_true,SolanaM.pure,sec,lim,Bool.and_eq_true,
      decide_eq_true_eq,ge_iff_le,endTime]
    split <;> rfl
  simp only [matchEpoch,ite_false,SolanaM.fail]
  rfl

def expected (a f x : Raw) (requested : Nat) : Option Ptr :=
  match context a f x with
  | some error => some error
  | none => if requested = read a.data 197 8 then none else some 6031

theorem ready : expected a f x requested = none ↔
    FundContext.Ready a f x ∧ requested = read a.data 197 8 := by
  have index : (int a 181 16).natAbs ≤ 10^21 ↔ Portfolio.within (int a 181 16) Epoch.scale = true := by
    simp only [Portfolio.within,Epoch.scale,Bool.and_eq_true,decide_eq_true_eq];omega
  simp only [expected,context,FundContext.Ready,← index]
  grind

theorem branch (im : FundContext.Images s ap fp xp a f x) (mp old : Ptr) :
    Fund.finish mp ap fp xp old s =
      match expected a f x old.toNat with
      | some err => .err err s
      | none => FundFinish.timed mp ap fp xp old s := by
  rw [FundFinish.parts]
  have epoch : (s.readU64 (ap+197)).toNat = read a.data 197 8 :=
    read64 im.risk 197 (by rw [im.riskSize];decide)
  have guard : (s.readU64 (ap+197) == old) = true ↔ old.toNat = read a.data 197 8 := by
    rw [beq_iff_eq,← UInt64.toNat_inj,epoch,eq_comm]
  simp only [Bind.bind,SolanaM.bind,check im,expected]
  cases context a f x with
  | some code => rfl
  | none =>
    simp only [response,FundFinish.checkEpoch,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
      SolanaM.require,guard]
    by_cases same : old.toNat = read a.data 197 8 <;> simp only [same,ite_true,ite_false] <;> rfl

end Program.BankFundContext
