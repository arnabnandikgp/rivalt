import BankFundHeader

namespace Program.BankFundFrame
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace

open BankFundService
open BankFundLinked ObserveFundHost
variable {oracle : Key} {lookup : Derive}
open CreateBank BankFundDecision
variable {post : SvmState} {x y r : Raw} {ys zs : Bytes}
open BankFundHeader
variable (body : Body xs (receiver s p xs len)) (h : BankFundService.Runtime s p xs len e keys)
    (yes : auth (slots p xs len) s = .ok () t) (both : Both t v (slots p xs len))
    (save : ObserveFundFinish.Saved v post (slots p xs len) bs ys zs)
    (riskSize : bs.length = 243) (fundSize : ys.length = 283)

/- The risk header stays fixed. The two new records each gain an owner,
a balance, a length and data. The governor pays both rents. -/
def Only (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  ∀ k : Ptr, s.stackSp.toNat ≤ k.toNat →
    Outside (accPtr p xs 0) (accPtr p xs 6) 283 k →
    Outside (accPtr p xs 0) (accPtr p xs 7) 150 k →
    ¬ inSpanNat (AccountView.dataPtr (accPtr p xs 5)) 243 k → post.mem k = s.mem k

include body h yes both save riskSize fundSize

theorem frame : Only s post p xs ∧ post.logs = s.logs := by
  obtain ⟨u,op,next⟩ := both
  have start := BankFundService.start body h yes
  have one := first body h yes op
  have two := second body h yes op next
  obtain ⟨w,check,out⟩ := save.writes
  have quiet : post.logs = v.logs := congrArg (fun z => z.2.2.1) (out.quiet.trans check.trace)
  have silent : t.logs = s.logs := congrArg (fun z => z.2.2.1) start.trace
  refine ⟨?_,quiet.trans (two.frame.logs.trans (one.frame.logs.trans silent))⟩
  intro k high x y z
  have level := start.level
  have left := one.depth
  have right := two.depth
  have tab := (context body h).table
  have cnt := body.count
  have no : ¬ inSpanNat (AccountView.dataPtr (accPtr p xs 6)) ys.length k := by
    have info := x.2
    unfold inSpanNat at info ⊢
    have idx : 6 < xs.length := by omega
    rw [BankSetupRegion.owner tab idx,show (283:Ptr).toNat = 283 by rfl] at info
    rw [fundSize,(bound tab idx).data]
    omega
  rw [← riskSize] at z
  exact (out.frame k z no).trans ((check.keep k (by omega)).trans
    ((two.frame.keep k (by omega) y).trans ((one.frame.keep k (by omega) x).trans (start.keep k high))))

theorem headers :
    Header post (accPtr p xs 6) 283 e.runtime.clearing ∧
    Header post (accPtr p xs 7) 150 e.runtime.clearing := by
  obtain ⟨left,right⟩ := allocated body h yes both
  have tab := (context body h).table
  have cnt := body.count
  have lo := tab.below
  have lev := BankFundRead.depth body h yes both
  obtain ⟨w,check,out⟩ := save.writes
  have r := boundary tab (i := 5) (j := 6) (by decide) (by omega) (n := 243) (by decide)
  have f := boundary tab (i := 6) (j := 7) (by decide) (by omega) (n := 283) (by decide)
  unfold GovernRoute.data at r f
  have idx : 6 < xs.length := by omega
  have jdx : 7 < xs.length := by omega
  have mid := (bound tab idx).data
  have endAt := (bound tab jdx).data
  have above := (bound tab idx).base
  have top := (AccountView.dataPtr (accPtr p xs 7)).toNat_lt
  have same {k : Ptr} (low : (accPtr p xs 6).toNat ≤ k.toNat)
      (no : ¬ inSpanNat (AccountView.dataPtr (accPtr p xs 6)) ys.length k) :
      post.mem k = v.mem k :=
    (out.frame k (by change ¬ inSpanNat (AccountView.dataPtr (accPtr p xs 5)) bs.length k
                     unfold inSpanNat;omega) no).trans (check.keep k (by omega))
  constructor
  · apply carry left _ (by omega)
    intro k l hi
    exact same l (by unfold inSpanNat;omega)
  · apply carry right _ (by omega)
    intro k l hi
    exact same (by omega) (by unfold inSpanNat;omega)

end Program.BankFundFrame
