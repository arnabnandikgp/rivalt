import BankSampleReceipt

namespace Program.BankSampleWords
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink
open BankSampleDecision BankTrace BankAdminAttempt
open FundSampleData FundSampleHost FundingWire
variable {x : Raw} {ix : Bytes} {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}

theorem increment {prior next : UInt64} (ok : Transfer.next prior = some next) :
    next.toNat = prior.toNat + 1 := by
  have limit : prior.toNat + 1 < 2^64 := by
    apply Classical.byContradiction
    intro no
    rw [BankActivationResult.full.mpr no] at ok
    contradiction
  unfold Transfer.next at ok
  split at ok
  · rw [← Option.some.inj ok,UInt64.toNat_add,UInt64.toNat_one,Nat.mod_eq_of_lt limit]
  contradiction

theorem fields (size : x.data.length = 150) (len : ix.length = 168)
    (out : post.data = (updated x ix seq now price y).data) :
    post.data.take 50 = x.data.take 50 ∧ word post 50 = seq ∧
      field post 58 8 = encode 8 now.toNat ∧ field post 102 16 = (ix.drop 24).take 16 ∧
      field post 118 32 = ix.drop 136 := by
  let b := FundSampleWrite.fields ix seq now (WideDivide.pack price.ticks) (WideDivide.pack y.1) y.2
  have widthB : b.length = 100 := by simp [b,FundSampleWrite.fields,width,len]
  have placed := overwrite x.data b 50 (by omega)
  have inside := placed.2.2.1
  rw [widthB] at inside
  have block : field post 50 100 = b := by rw [field,out];exact inside
  unfold b FundSampleWrite.fields at block
  obtain ⟨pre,digest⟩ := BankSlices.splitAt (n := 68) (k := 32) (by simp [width,len])
    (by simp [len]) block
  obtain ⟨data,observed⟩ := BankSlices.splitAt (n := 52) (k := 16) (by simp [width])
    (by simp [len]) pre
  have head := (BankSlices.splitAt (n := 48) (k := 4) (by simp [width]) (width ..) data).1
  have pair := (BankSlices.splitAt (n := 32) (k := 16) (by simp [width]) (width ..) head).1
  have both := (BankSlices.splitAt (n := 16) (k := 16) (by simp [width]) (width ..) pair).1
  obtain ⟨sequence,stamp⟩ := BankSlices.splitAt (n := 8) (k := 8) (width ..) (width ..) both
  refine ⟨by rw [out];exact placed.2.1,?_,stamp,observed,digest⟩
  change UInt64.ofNat (decode (field post 50 8)) = _
  rw [sequence,roundTrip _ _ seq.toNat_lt,UInt64.ofNat_toNat]

end Program.BankSampleWords
