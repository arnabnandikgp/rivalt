import MakerQuoteClock

namespace Program.MakerQuoteRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteClock (Context)
open MakerQuoteRule (live valid order response)
open MakerQuoteReply (Returned)
variable {s t : SvmState} {p a ix : Ptr} {b r : Raw} {msg : Bytes} {e : MakerRule.Env}

def status (e : MakerRule.Env) (msg : Bytes) (b r : Raw) : Option Ptr :=
  if MakerQuoteRule.identity msg b then
    if live e msg b r then
      if MakerQuoteRule.valid b.data (order msg r) then none else some 6004
    else some 6003
  else some 6001

theorem failed {α β : Type} {op : SolanaM α} {code : Ptr} (err : op s = .err code t)
    (k : α → SolanaM β) : (op >>= k) s = .err code t := by
  simp only [Bind.bind,SolanaM.bind,err]

theorem complete (h : Context s p a ix b r msg e) :
    (status e msg b r = none ∧ ∃ post, MakerQuote.read p a ix s = .ok () post ∧
      Returned s post (response msg b r)) ∨
    (∃ code, status e msg b r = some code ∧
      MakerQuote.read p a ix s = .err code (MakerClock.stamp s) ∧
      traceOf (MakerClock.stamp s) = traceOf s) := by
  obtain ⟨call,frame,clock,im⟩ := MakerQuoteClock.clock h
  have identity := MakerQuoteMeta.fields im
  have time := MakerQuoteMeta.time im clock
  have answer := MakerQuoteCalculate.complete im
  rw [MakerQuoteResult.Matches] at answer
  rw [MakerQuoteClock.run call]
  unfold status
  cases eq : MakerQuoteRule.identity msg b
  · rw [eq,ite_eq_right (by decide)] at identity
    exact .inr ⟨6001,rfl,failed identity _,frame.trace⟩
  rw [eq,ite_eq_left rfl] at identity
  rw [MakerClock.bind identity]
  cases age : live e msg b r
  · rw [age,ite_eq_right (by decide)] at time
    exact .inr ⟨6003,rfl,failed time _,frame.trace⟩
  rw [age,ite_eq_left rfl] at time
  rw [MakerClock.bind time]
  cases good : MakerQuoteRule.valid b.data (order msg r)
  · rw [good,ite_eq_right (by decide)] at answer
    exact .inr ⟨6004,rfl,answer,frame.trace⟩
  rw [good,ite_eq_left rfl] at answer
  obtain ⟨t,ok,result⟩ := answer
  exact .inl ⟨rfl,t,ok,MakerQuoteClock.returned frame rfl result⟩

end Program.MakerQuoteRead
