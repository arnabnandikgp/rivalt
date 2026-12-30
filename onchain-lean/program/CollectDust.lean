import CollectDebit

namespace Program.CollectDust
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge

/-! Only the last positive debt gets the residual ticks. The
following zero-debt rows skip the credit operation altogether. -/
def write (ctx r charged : Ptr) : SolanaM Unit := do
  if ← Wide.less (ctx+128) (ctx+80) then
    Wide.set (r+64) 0 0
  else
    Wide.product (r+64) charged 1000000000000
    Wide.sub (r+64) (r+64) (ctx+80)

variable {total paid d : Nat} {s t : SvmState} {ctx r charged : Ptr}

theorem step (h : Budget total paid d) (pos : 0 < d)
    (sum : value s (ctx+80) = total) (next : value s (ctx+128) = paid+d)
    (bill : charged.toNat = billed (paid+d)) (fit : Fits (r+64)) (room : Fits (ctx+80))
    (sep : Apart (r+64) (ctx+80)) :
    WideOperation.Writes s (write ctx r charged) (r+64) (surplus total paid d) := by
  have test := WideOperation.less s (ctx+128) (ctx+80)
  rw [sum,next] at test
  by_cases lt : paid + d < total
  · rw [surplus,ite_eq_right (by omega)]
    obtain ⟨t,ok,out⟩ := WideOperation.set s fit 0 0
    refine ⟨t,?_,out⟩
    simp only [write,Bind.bind,SolanaM.bind,test,decide_eq_true lt,ite_true,ok]
  have last : paid + d = total := Nat.le_antisymm h.bound (by omega)
  obtain ⟨u,mul,prod⟩ := WideOperation.product s fit charged 1000000000000
  obtain ⟨y,sub,diff⟩ := WideOperation.sub u fit (r+64) (ctx+80)
  rw [prod.eq,prod.other room sep,sum,bill,last,
    show (1000000000000 : UInt64).toNat = 1000000000000 by rfl] at diff
  have bounds := CollectCharge.round total
  have wrap : (2^128 + billed total * 1000000000000 - total) % 2^128 =
      surplus total paid d := by
    rw [surplus,ite_eq_left ⟨pos,last⟩]
    omega
  rw [wrap] at diff
  refine ⟨y,?_,Stored.append (by exact prod) diff⟩
  simp only [write,Bind.bind,SolanaM.bind,test,decide_eq_false lt,Bool.false_eq_true,
    ite_false,mul,sub]

end Program.CollectDust
