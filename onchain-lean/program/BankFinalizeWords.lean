import BankFinalizeCap

namespace Program.BankFinalizeWords
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}

/-! Read the new index, epoch and deadline from the final byte image.
In particular the independent counter store cannot change these words. -/
theorem fields (a f : Raw) (y : Int × Nat) (seq : UInt64) (sz : a.data.length = 243) :
    let post := FundFinalPlan.risk a f y seq
    field post 181 16 = FundingWire.enc 16 (FundFinalPlan.index a f y) ∧
    field post 197 8 = encode 8 (FundFinalPlan.epoch a+1) ∧
    field post 205 8 = FundingWire.enc 8 (FundFinalPlan.next a f) := by
  let b := FundRiskWrite.fields a f y
  have len : b.length = 32 := by simp [b,FundRiskWrite.fields,FundingWire.enc,width]
  have placed := overwrite a.data b 181 (by omega)
  have size := placed.1
  have inside := placed.2.2.1
  rw [len] at inside
  have frame := ObserveProject.outside (xs := Wire.put a.data 181 b)
    (encode 8 seq.toNat) 230 181 32 (by rw [width];omega) (.inl (by decide))
  have block : field (FundFinalPlan.risk a f y seq) 181 32 = b := frame.trans inside
  unfold b FundRiskWrite.fields at block
  obtain ⟨pair,endAt⟩ := BankSlices.splitAt (n := 24) (k := 8)
    (by simp [FundingWire.enc,width]) (width ..) block
  obtain ⟨index,epoch⟩ := BankSlices.splitAt (n := 16) (k := 8) (width ..) (width ..) pair
  exact ⟨index,epoch,endAt⟩

theorem epoch (cfg : FundConfig.Valid f) (ready : FundContext.Ready a f x)
    (ok : FundingWire.finish c m a f x requested = some out) (sz : a.data.length = 243) :
    requested = read a.data 197 8 ∧ read out.risk.data 197 8 = requested + 1 := by
  obtain ⟨y,seq,plan,rfl⟩ := (FundFinalHost.host ready cfg m out).mp ok
  have cap : FundFinalPlan.epoch a + 1 < 256^8 := plan.2.2.2.2.1
  have image := (fields a f y seq sz).2.1
  exact ⟨plan.1,(congrArg decode image).trans ((roundTrip _ _ cap).trans
    (congrArg (fun n => n + 1) plan.1.symm))⟩

end Program.BankFinalizeWords
