import BankEpochReports

namespace Program.BankFundReset
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleRuntime
open BankSampleInterval BankHeldInterval BankCloseValue FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {x f prev risk fund : Raw}
    {sched : Epoch.Schedule} {start stop finish : Int}
open BankEpochBook
variable {points : List Point} {point : Point} {time : Int}
open BankEpochAccumulator
open BankEpochStep

theorem zeroWindow (width : x.data.length = 150) (image : prev.data = (FundFinalPlan.reset risk x).data) :
    field prev 50 52 = Creation.zeros 52 := by
  let data := encode 8 (FundFinalPlan.epoch risk+1) ++ Creation.zeros 52
  have size : data.length = 60 := by simp [data,Creation.zeros,Wire.width]
  have placed := (overwrite x.data data 42 (by omega)).2.2.1
  rw [size] at placed
  have block : field prev 42 60 = data := by rw [field,image];exact placed
  exact (BankSlices.splitAt (n := 8) (k := 52) (Wire.width ..) (by simp [Creation.zeros]) block).2

theorem reset (zero : field prev 50 52 = Creation.zeros 52) :
    acc prev = ⟨0,0,0,0,0⟩ := by
  have readZero (i n : Nat) (bound : i+n ≤ 52) :
      read prev.data (50+i) n = decode (((Creation.zeros 52).drop i).take n) := by
    rw [← zero,field,List.drop_take,List.take_take,Nat.min_eq_left (by omega),List.drop_drop]
    rfl
  have a : read prev.data 50 8 = 0 := (readZero 0 8 (by decide)).trans (by decide)
  have b : read prev.data 58 8 = 0 := (readZero 8 8 (by decide)).trans (by decide)
  have d : read prev.data 66 16 = 0 := (readZero 16 16 (by decide)).trans (by decide)
  have g : read prev.data 82 16 = 0 := (readZero 32 16 (by decide)).trans (by decide)
  have k : read prev.data 98 4 = 0 := (readZero 48 4 (by decide)).trans (by decide)
  simp only [acc,word,int,RiskWire.signed,a,b,d,g,k]
  rfl

theorem schedule (width : f.data.length = 283) (image : prev.data = (carry f risk stop).data) :
    config prev = config f := by
  have prefixEq : prev.data.take 53 = f.data.take 53 := by
    rw [image]
    simp only [carry]
    split
    · simp only [Wire.put,List.append_assoc]
      have le : 53 ≤ offset f := by unfold offset;omega
      rw [List.take_append_of_le_length (by rw [List.length_take,width];omega),
        List.take_take,Nat.min_eq_left le]
    rfl
  have conf (bs : Bytes) : read bs 42 1 = read (bs.take 53) 42 1 := by
    rw [Wire.read,Wire.read,List.drop_take,List.take_take];rfl
  have cap (bs : Bytes) : read bs 51 2 = read (bs.take 53) 51 2 := by
    rw [Wire.read,Wire.read,List.drop_take,List.take_take];rfl
  rw [config,config,byte,byte,conf prev.data,cap prev.data,prefixEq,← conf,← cap]

end Program.BankFundReset
