import BankSampleCodes

namespace Program.BankIndexRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}

/- Use the exact economic fields of the portfolio reader. This is a
valuation, independent of whether a later reader accepts a stale mark. -/
def value (r : Raw) (mid : UInt32) (leg : Leg) : Portfolio.Row :=
  ⟨mid,leg,int r 135 16 * Portfolio.quantum,int r 181 16,
    read r.data 177 2,read r.data 179 2⟩

theorem load {runtime : Runtime} {domain : Key} {records : List Raw}
    {addresses : RiskWire.Keys} {out : Portfolio.Row}
    (found : RiskWire.lookup records addresses.risk = some a)
    (ok : RiskWire.load runtime c domain records addresses mid leg = some out) :
    out = value a mid leg := by
  simp [RiskWire.load,found,Option.bind_eq_some_iff,guard] at ok
  obtain ⟨_,_,_,_,_,_,_,_,rfl⟩ := ok
  rfl

theorem fieldEq {i n width : Nat} (same : after.data.take width = before.data.take width)
    (fit : i+n ≤ width) : read after.data i n = read before.data i n := by
  have part (data : Bytes) : read data i n = read (data.take width) i n := by
    simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (show n ≤ width-i by omega)]
  rw [part,same,←part]

structure Move (before after : Raw) (delta : Int) : Prop where
  price : int after 135 16 = int before 135 16
  initial : read after.data 177 2 = read before.data 177 2
  maintenance : read after.data 179 2 = read before.data 179 2
  index : int after 181 16 = int before 181 16 + delta

theorem shifted (h : Move before after delta) (mid : UInt32) (leg : Leg) :
    value after mid leg = {value before mid leg with index := (value before mid leg).index + delta} := by
  simp only [value,h.price,h.initial,h.maintenance,h.index]

theorem move (same : after.data.take 181 = before.data.take 181)
    (idx : int after 181 16 = int before 181 16 + delta) : Move before after delta := by
  refine ⟨?_,fieldEq same (by decide),fieldEq same (by decide),idx⟩
  simp only [int,RiskWire.signed,fieldEq (i := 135) (n := 16) same (by decide)]

end Program.BankIndexRow
