import BankFunding

namespace Program.BankSampleValue
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleForm BankSampleRuntime
open BankSampleDecision BankSampleProgress FundSampleData FundSampleHost FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {post x a f : Raw} {ix : Bytes}
    {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}

theorem ticks (sz : x.data.length = 150) (l : ix.length = 168)
    (seq now : UInt64) (price : Epoch.Quotient) (y : Int × Nat) :
    field (updated x ix seq now price y) 66 16 = enc 16 price.ticks := by
  let b := FundSampleWrite.fields ix seq now (WideDivide.pack price.ticks) (WideDivide.pack y.1) y.2
  have size : b.length = 100 := by simp [b,FundSampleWrite.fields,l,width]
  have out := (overwrite x.data b 50 (by omega)).2.2.1
  rw [size] at out
  have block : field (updated x ix seq now price y) 50 100 = b := out
  unfold b FundSampleWrite.fields at block
  have first := (BankSlices.splitAt (n := 68) (k := 32) (by simp [width,l]) (by simp [l]) block).1
  have second := (BankSlices.splitAt (n := 52) (k := 16) (by simp [width]) (by simp [l]) first).1
  have third := (BankSlices.splitAt (n := 48) (k := 4) (by simp [width]) (width ..) second).1
  have fourth := (BankSlices.splitAt (n := 32) (k := 16) (by simp [width]) (width ..) third).1
  exact (BankSlices.splitAt (n := 16) (k := 16) (by simp [width]) (width ..) fourth).2

theorem signed {i : Nat} {z : Int} (image : field x i 16 = enc 16 z) (fits : z.natAbs < 2^127) :
    int x i 16 = z := by
  have bound : WideDivide.pack z < 256^16 := by unfold WideDivide.pack;omega
  have eq : read x.data i 16 = WideDivide.pack z := (congrArg decode image).trans (roundTrip _ _ bound)
  apply Eq.trans _ (FundSigned.representable z fits)
  rw [int,RiskWire.signed,eq,FundSigned.signed]
  split <;> split <;> omega

theorem values (sz : x.data.length = 150) (l : ix.length = 168)
    (plan : Plan e.clock a f x ix price y seq) (out : post.data = (updated x ix seq now price y).data) :
    (acc post).rate = price.ticks ∧ (acc post).integral = y.1 ∧ (acc post).covered = y.2 := by
  have rate := (FundPremium.bounded plan.1).1
  obtain ⟨area,period⟩ := FundInterval.bound plan.2.2.1
  have bound : (config f).seconds ≤ 3600 := by
    unfold config Epoch.schedule
    split <;> simp
  obtain ⟨_,_,cov,sum⟩ := recorded sz l seq now price y
  have tick := ticks sz l seq now price y
  change int post 66 16 = _ ∧ int post 82 16 = _ ∧ read post.data 98 4 = _
  refine ⟨signed ?_ (by omega),signed ?_ (by omega),?_⟩
  · rw [field,out];exact tick
  · rw [field,out];exact sum
  · rw [out];exact (congrArg decode cov).trans (roundTrip _ _ (by omega))

end Program.BankSampleValue
