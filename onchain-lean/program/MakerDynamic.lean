import MakerChecks
import FundReportInput

namespace Program.MakerDynamic
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}

def checks (actor bound acc ix clock : Ptr) : SolanaM Unit := do
  let b := AccountView.dataPtr bound
  let a := AccountView.dataPtr acc
  let slot ← loadU64 clock 0
  let time ← loadU64 clock 32
  let owner ← pubkeyEq (AccountView.keyPtr actor) (b+10)
  let updater ← pubkeyEq (AccountView.keyPtr actor) (b+142)
  let expiry ← loadU64 b 174
  SolanaM.require (owner || (updater && slot < expiry)) 6002
  let epoch ← loadU64 b 182
  let seq ← loadU64 a 50
  let expected ← loadU64 ix 8
  let previous ← loadU64 ix 16
  SolanaM.require (epoch == expected && seq == previous) 6003
  let anchor ← loadU64 ix 24
  SolanaM.require (time < 0x8000000000000000 && 0 < anchor && anchor <= 1000000) 6004
  SolanaM.require (seq != 0xffffffffffffffff) 6003
  MakerCommit.finish bound a epoch seq anchor slot time

theorem splitUpdate :
    MakerPublish.update actor book acc ix = (do
      let clock ← stackAlloc 40
      Owner.check ((← getClock clock) == 0)
      checks actor book acc ix clock : SolanaM Unit) := by rfl

abbrev data := AccountView.dataPtr
abbrev name := AccountView.keyPtr

theorem loaded {o u : Bool}
    (first : pubkeyEq (name actor) (data book+10) s = .ok o s)
    (second : pubkeyEq (name actor) (data book+142) s = .ok u s) :
    checks actor book acc ix clk s =
      match MakerChecks.fault o u (s.readU64 clk) (s.readU64 (data book+174))
        (s.readU64 (data book+182)) (s.readU64 (data acc+50))
        (s.readU64 (ix+8)) (s.readU64 (ix+16)) (s.readU64 (ix+24)) (s.readU64 (clk+32)) with
      | some c => .err c s
      | none => MakerCommit.finish book (data acc) (s.readU64 (data book+182))
          (s.readU64 (data acc+50)) (s.readU64 (ix+24)) (s.readU64 clk) (s.readU64 (clk+32)) s := by
  unfold data name at *
  simp only [checks,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,
    first,second,SolanaM.require,MakerChecks.fault]
  by_cases auth : (o || (u && s.readU64 clk < s.readU64 (AccountView.dataPtr book+174))) = true
  · simp only [auth,ite_true,SolanaM.pure]
    by_cases seq : (s.readU64 (AccountView.dataPtr book+182) == s.readU64 (ix+8) &&
        s.readU64 (AccountView.dataPtr acc+50) == s.readU64 (ix+16)) = true
    · simp only [seq,ite_true,SolanaM.pure]
      by_cases valid : (s.readU64 (clk+32) < 0x8000000000000000 && 0 < s.readU64 (ix+24) &&
          s.readU64 (ix+24) <= 1000000) = true
      · simp only [valid,ite_true,SolanaM.pure]
        by_cases last : (s.readU64 (AccountView.dataPtr acc+50) != 0xffffffffffffffff) = true <;>
          simp only [last,ite_true,Bool.false_eq_true,ite_false,SolanaM.pure,SolanaM.fail]
      · simp only [valid,Bool.false_eq_true,ite_false,SolanaM.fail]
    · simp only [seq,Bool.false_eq_true,ite_false,SolanaM.fail]
  · simp only [auth,Bool.false_eq_true,ite_false,SolanaM.fail]

end Program.MakerDynamic
