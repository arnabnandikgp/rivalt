import TradeSnapshot
import PlaceBinding
import BankActivationLimit
import CollectRates

namespace Program.TradePolicy
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankActivationClock (response)
variable {s : SvmState} {p d slot now : Ptr} {st a : Raw}

def profile (st a : Raw) : Option Ptr :=
  if byte a 8 = 7 then
    if (byte a 10 = 1 ∨ byte a 10 = 2) ∧ 0 < word a 230 ∧ word a 169 = word st 42 then
      none else some 6018
  else some 6004

def current (a : Raw) (slot : Nat) (now : Int) : Option Ptr :=
  let seen := Wire.read a.data 119 8
  let published := (word a 127).toBitVec.toInt
  if seen ≤ slot ∧ slot - seen ≤ 4000 ∧ 0 ≤ published ∧ published ≤ now ∧ now - published ≤ 600 then
    if now < (word a 205).toBitVec.toInt then
      if byte a 213 ≤ 2 ∧ 0 < word a 214 ∧ (byte a 213 = 0 ∨ 0 < word a 222)
        then none else some 6020
    else some 6019
  else some 6018

theorem revision (state : BytesAt s p st.data) (sl : st.data.length = 51)
    (im : BytesAt s d a.data) (sz : a.data.length = 243) :
    TradeSnapshot.profile p d s = response s (profile st a) := by
  have ver : s.mem (d+8) = byte a 8 := AccountImage.asByte im 8 (by omega)
  have kind : s.mem (d+10) = byte a 10 := AccountImage.asByte im 10 (by omega)
  have seq : s.readU64 (d+230) = word a 230 := OwnerRead.wordAt im 230 (by omega)
  have rev : s.readU64 (d+169) = word a 169 := OwnerRead.wordAt im 169 (by omega)
  have market : s.readU64 (p+42) = word st 42 := OwnerRead.wordAt state 42 (by omega)
  simp only [TradeSnapshot.profile,Bind.bind,SolanaM.bind,SolanaM.require,loadU8,rawLoadU8,
    loadU64,rawLoadU64,SvmState.readU8,ver,beq_iff_eq,profile]
  by_cases yes : byte a 8 = 7
  · simp only [yes,ite_true,SolanaM.pure,kind,seq,rev,market,Bool.and_eq_true,
      Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq,gt_iff_lt,and_assoc]
    split <;> rfl
  · simp only [yes,ite_false,SolanaM.fail];rfl

theorem window (im : BytesAt s d a.data) (sz : a.data.length = 243) :
    TradeSnapshot.current d slot now s =
      response s (current a slot.toNat now.toBitVec.toInt) := by
  have seen : (s.readU64 (d+119)).toNat = Wire.read a.data 119 8 := read64 im 119 (by omega)
  have time : s.readU64 (d+127) = word a 127 := OwnerRead.wordAt im 127 (by omega)
  have next : s.readU64 (d+205) = word a 205 := OwnerRead.wordAt im 205 (by omega)
  have flag : s.mem (d+213) = byte a 213 := AccountImage.asByte im 213 (by omega)
  have pol : s.readU64 (d+214) = word a 214 := OwnerRead.wordAt im 214 (by omega)
  have epoch : s.readU64 (d+222) = word a 222 := OwnerRead.wordAt im 222 (by omega)
  simp only [TradeSnapshot.current,Bind.bind,SolanaM.bind,SolanaM.require,loadU8,rawLoadU8,
    loadU64,rawLoadU64,SvmState.readU8,current,Bool.and_eq_true,
    decide_eq_true_eq,RouteTime.recent,RouteRule.Recent,seen,time,FundFresh.less]
  by_cases yes : RouteRule.Recent (Wire.read a.data 119 8) slot.toNat
      (word a 127).toBitVec.toInt now.toBitVec.toInt
  · unfold RouteRule.Recent at yes
    simp only [yes,true_and,ite_true,SolanaM.pure,next]
    by_cases due : now.toBitVec.toInt < (word a 205).toBitVec.toInt
    · simp only [due,ite_true,SolanaM.pure,flag,pol,epoch,Bool.or_eq_true,
        beq_iff_eq,decide_eq_true_eq,gt_iff_lt,and_assoc]
      split <;> rfl
    · simp only [due,ite_false,SolanaM.fail];rfl
  · unfold RouteRule.Recent at yes
    simp only [yes,ite_false,SolanaM.fail];rfl

end Program.TradePolicy
