import FirmInstalled

namespace Program.FirmTransitions
open Venue Wire
open CashAccounts CashWire FirmRule FirmWriteRule FirmInstalled

variable {e : Env} {rt : FirmWriteRule.Runtime} {ix : Bytes} {gov o cfg reg cap book sys out : Raw}
    {balances : List Nat}

theorem published (ok : publish e ix [o,reg,cap,book] = some [o,reg,cap,out]) :
    Installed book out (ix.drop 16) (word cap 158) := by
  simp [publish,guard,Option.bind_eq_some_iff] at ok
  exact installed (FirmRule.size ok.1.2.2.2.2.1) ok.2

theorem newSize (e : Env) (o cap book : Raw) (bump : UInt8) :
    (blank e o cap book bump).data.length = 1750 := by
  simp only [blank,List.length_append,Governance.asBytes,Wire.width,List.length_replicate]
  rfl

theorem enrolled {g b c r l s : Nat} (ok : enroll rt ix [gov,o,cfg,reg,cap,book,sys] [g,b,c,r,l,0,s] =
      some ([gov,o,cfg,reg,cap,out,sys],balances)) :
    (∃ bump, prepare rt [gov,o,cfg,reg,cap,book,sys] [g,b,c,r,l,0,s] = some bump ∧
      Installed (blank rt.env o cap book bump) out (ix.drop 8) (word cap 158)) ∧
    balances.sum = [g,b,c,r,l,0,s].sum ∧ balances[5]? = some (rent rt) ∧
    (balances[1]? = some 0 ∨ 128*rt.rate ≤ balances[1]?.getD 0) := by
  simp [enroll,guard,Option.bind_eq_some_iff] at ok
  obtain ⟨bump,found,conditions,_,done,rfl,rfl⟩ := ok
  refine ⟨⟨bump,found,installed (newSize ..) done⟩,?_⟩
  simp
  omega

end Program.FirmTransitions
