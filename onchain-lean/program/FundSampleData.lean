import FundSampleWrite

namespace Program.FundSampleData
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire

def fraction (p : Quotient) := enc 16 p.ticks ++ enc 16 p.remainder ++ encode 16 p.denominator

def updated (x : Raw) (ix : Bytes) (seq now : UInt64) (p : Quotient) (y : Int × Nat) :=
  FundSampleWrite.record x ix seq now (WideDivide.pack p.ticks) (WideDivide.pack y.1) y.2

def event (r m a f x : Raw) (ix : Bytes) (seq : UInt64) (c : RiskWire.Clock)
    (p : Quotient) (y : Int × Nat) :=
  [127,80,202,88,99,228,212,75,7] ++ field m 42 4 ++ asBytes r.account.key ++
    field x 42 8 ++ encode 8 seq.toNat ++ encode 8 c.slot ++ enc 8 c.time ++ (ix.drop 24).take 16 ++
    (ix.drop 88).take 16 ++ (ix.drop 120).take 16 ++ (ix.drop 104).take 16 ++
    field a 135 16 ++ field a 79 40 ++ field f 55 8 ++ ix.drop 136 ++ enc 16 p.ticks ++
    enc 16 p.remainder ++ encode 16 p.denominator ++ encode 4 y.2 ++ enc 16 y.1

theorem slice (pre data post : Bytes) (i n : Nat) (h : pre.length = i) (k : data.length = n) :
    ((pre++(data++post)).drop i).take n = data := by
  rw [List.drop_left' h,List.take_left' k]

variable {x : Raw} {ix : Bytes}

theorem recorded (size : x.data.length = 150) (n : ix.length = 168)
    (seq now : UInt64) (p : Quotient) (y : Int × Nat) :
    let z := updated x ix seq now p y
    field z 42 16 = field x 42 8 ++ encode 8 seq.toNat ∧
    field z 58 8 = encode 8 now.toNat ∧
    field z 98 4 = encode 4 y.2 ∧ field z 82 16 = enc 16 y.1 := by
  let a := encode 8 seq.toNat
  let b := encode 8 now.toNat
  let d := enc 16 p.ticks
  let e := enc 16 y.1
  let f := encode 4 y.2
  let g := (ix.drop 24).take 16 ++ ix.drop 136
  let z := (updated x ix seq now p y).data
  have out : z = x.data.take 50 ++ a ++ b ++ d ++ e ++ f ++ g := by
    have bound : 50 + (FundSampleWrite.fields ix seq now (WideDivide.pack p.ticks)
        (WideDivide.pack y.1) y.2).length = 150 := by
      simp [FundSampleWrite.fields,width,n]
    unfold z updated FundSampleWrite.record
    simp only [Wire.put,bound,List.drop_of_length_le (Nat.le_of_eq size),List.append_nil]
    simp only [FundSampleWrite.fields,List.append_assoc,a,b,d,e,f,g,enc,WideDivide.pack];rfl
  have len : (x.data.take 50).length = 50 := by simp [size]
  have rest (j : Nat) (k : Nat) : (z.drop j).take k = ((x.data.take 50 ++ a ++ b ++ d ++ e ++ f ++ g).drop j).take k := by rw [out]
  have prefixLen : (field x 42 8).length = 8 := by simp [field,size]
  refine ⟨?_,?_,?_,?_⟩
  · change (z.drop 42).take 16 = field x 42 8 ++ a
    have split : x.data.take 50 = x.data.take 42 ++ field x 42 8 := by
      rw [show 50 = 42+8 by rfl,List.take_add];rfl
    rw [out,split]
    have eq := slice (x.data.take 42) (field x 42 8 ++ a) (b++d++e++f++g) 42 16
      (by simp [size]) (by simp [prefixLen,a,width])
    simpa only [List.append_assoc] using eq
  · change (z.drop 58).take 8 = b
    rw [rest]
    simpa only [List.append_assoc] using slice (x.data.take 50 ++ a) b (d++e++f++g) 58 8
      (by simp [len,a,width]) (width ..)
  · change (z.drop 98).take 4 = f
    rw [rest]
    simpa only [List.append_assoc] using slice (x.data.take 50 ++ a ++ b ++ d ++ e) f g 98 4
      (by simp [len,a,b,d,e,enc,width]) (width ..)
  · change (z.drop 82).take 16 = e
    rw [rest]
    simpa only [List.append_assoc] using slice (x.data.take 50 ++ a ++ b ++ d) e (f++g) 82 16
      (by simp [len,a,b,d,enc,width]) (width ..)

theorem tagEq : encode 8 FundSampleEmit.tag.toNat ++ [7] = [127,80,202,88,99,228,212,75,7] := by decide

theorem assembled (z r m a f : Raw) (n : ix.length = 168) (seq : UInt64)
    (c : RiskWire.Clock) (p : Quotient) (y : Int × Nat)
    (epoch : field z 42 16 = field x 42 8 ++ encode 8 seq.toNat)
    (time : field z 58 8 = enc 8 c.time) (coverage : field z 98 4 = encode 4 y.2)
    (integral : field z 82 16 = enc 16 y.1) :
    FundSampleEmit.payload r m a f z ix (encode 8 c.slot) (fraction p) =
    event r m a f x ix seq c p y := by
  have trim : (ix.drop 136).take 32 = ix.drop 136 := List.take_of_length_le (by simp;omega)
  unfold field at epoch time coverage integral
  unfold FundSampleEmit.payload event fraction field
  rw [epoch,time,coverage,integral,trim,← tagEq]
  simp only [← List.append_assoc]

theorem payload (size : x.data.length = 150) (n : ix.length = 168)
    (seq now : UInt64) (c : RiskWire.Clock) (clock : now.toBitVec.toInt = c.time)
    (r m a f : Raw) (p : Quotient) (y : Int × Nat) :
    FundSampleEmit.payload r m a f (updated x ix seq now p y) ix (encode 8 c.slot) (fraction p) =
    event r m a f x ix seq c p y := by
  obtain ⟨epoch,time,coverage,integral⟩ := recorded size n seq now p y
  have timeEq : enc 8 c.time = encode 8 now.toNat := by
    rw [enc,← clock,show (256:Int)^8 = 2^64 by rfl,(GovernRenew.bits now).1]
  exact assembled _ r m a f n seq c p y epoch (time.trans timeEq.symm) coverage integral

end Program.FundSampleData
