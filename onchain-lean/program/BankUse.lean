import BankOwner

namespace Program.BankUse
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

/-! Project the margin fields used by signed routing, opening order
records and claiming funded profit. The signer is the address after
signature verification. These are only the authority checks. -/
def permitted (m : Raw) (who : Key) (time : Int) (bit : UInt8) :=
  byte m 82 == 0 && (who == key m 42 ||
    (who == key m 109 && (byte m 149 &&& bit) != 0 && decide (time < RiskWire.signed m.data 141 8)))

def route (m : Raw) (who : Key) (time : Int) (seq : UInt64) :=
  seq == word m 101 && permitted m who time (if byte m 79 == 1 then 8 else 1)

def openOrder (m : Raw) (who : Key) (time : Int) :=
  byte m 79 == 0 && permitted m who time 1

def requestProfit (m : Raw) (who : Key) (time : Int) (height : Nat) :=
  height == 1 && permitted m who time 4

theorem authorized :
    permitted m who time bit = true ↔ byte m 82 = 0 ∧
      (who = key m 42 ∨ active (decodeAt m.data 109) who time bit) := by
  simp only [permitted,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,bne_iff_ne,decide_eq_true_eq,
    active,decodeAt,Nat.reduceAdd,key,byte,and_assoc]
  exact and_congr Iff.rfl (or_congr Iff.rfl (and_congr Iff.rfl and_comm))

theorem closed (off : byte m 82 = 1) (height : Nat) :
    route m who time seq = false ∧ openOrder m who time = false ∧
      requestProfit m who time height = false := by
  simp [route,openOrder,requestProfit,permitted,off]

theorem owner (adm : OwnerContract.Active r o m) :
    o.signer = true ∧ byte m 82 = 0 ∧ key m 42 = o.account.key := by
  obtain ⟨sign,_,_,_,_,_,openM,_,key,_⟩ := adm
  exact ⟨sign,openM,key⟩

theorem prefixRead (same : out.data.take 101 = m.data.take 101) (endAt : i+n ≤ 101) :
    read out.data i n = read m.data i n := by
  have part (data : Bytes) : read data i n = read (data.take 101) i n := by
    simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (show n ≤ 101-i by omega)]
  rw [part,same,←part]

end Program.BankUse
