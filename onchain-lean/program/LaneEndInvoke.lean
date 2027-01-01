import LaneEndAdmission

namespace Program.LaneEndInvoke
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open LaneEndAddresses
open MakerExitLookup (regKey regResult marginResult)
open MakerExitHeader (checkReg)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneEndAuthority (BudgetOK RegOK LaneOK PosOK Rights env)
open BankTable (record descriptor)
variable {i used : Nat}
open LaneEndFront ( rights prepare)
open LaneEndCompare (allowed)
open LaneEndResponse (witnesses forecast)
open BankTable (records)
open LaneEndOutcome (Receipt)
variable {find : List Bytes → Option Key} {ix : Bytes} {n : Ptr} {k : Bool} {z : LaneEndWitness.Extra} {op : SolanaM Unit}
open LaneEndBankRows (Prefix ptr)
open LaneEndPostSetup (execute)

structure Context (s : SvmState) (p len pid : Ptr) (xs : List SerializedAccSpec)
    (e : FirmRule.Env) (find : List Bytes → Option Key) (keys : Nat → Key) : Prop where
  front : LaneEndFront.Context s p len pid xs e
  canonical : BankAlias.Canonical xs keys
  original : BankOriginal.Unique xs
  slot : e.slot = s.slot
  room : 1456 < s.stackSp.toNat
  aligned : s.stackSp.toNat%8 = 0
  ownerService : ∀ t, Frame s t 552 →
    LaneEndFind.answer (t.stackSp-128+88) (LaneEndFind.search t (ptr p xs 3) pid) =
      find (LaneEndWitness.residualSeeds (record s p xs 3))
  cashService : ∀ u, Frame s u 680 → ∀ j, 5 < j → j < xs.length →
    LaneEndLedgerView.cfg e (record s p xs 3) (LaneEndLookup.tail s p xs) = some (record s p xs j) →
      LaneEndDomain.Service u (ptr p xs j) pid (record s p xs j) find

def run (p pid : Ptr) (xs : List SerializedAccSpec) (n : Ptr) (k : Bool) : SolanaM Unit := do
  prepare p pid xs
  execute p xs n pid k

variable (ctx : Context s p len pid xs e find keys)
    (tag : ix.take 8 = selector k) (size : 6+n.toNat = xs.length)
include ctx

theorem derive (pre : prepare p pid xs s = .ok () t) (size : 6+n.toNat = xs.length) :
    Prefix s p len xs ∧ allowed s p xs e = true ∧
      LaneEndPostSetup.Context s t p len xs n pid 552 e find := by
  have spec := LaneEndPrepare.spec ctx.front
  have fr := spec.frame t pre
  have ok := spec.iff.mp ⟨t,pre⟩
  obtain ⟨allowed,active,live⟩ := LaneEndAuthority.equivalent.mp ok
  obtain ⟨_,ls,b,_,m,l,q⟩ := ok
  have level := fr.level
  have room := ctx.room
  have align := ctx.aligned
  exact ⟨⟨ctx.front.input,ctx.original,ctx.front.many,b.1.2.2.1,m.1.2.2.1,ls,q.1.2.2.1,l.2.2.2.1⟩,
    allowed,fr,size,keyAfter ctx.front.program fr,by omega,by omega,m.2.2.2.2.2.2.2,
    active,live,ctx.ownerService t fr,fun u next => ctx.cashService u (compose fr next)⟩

include tag size in
theorem complete : Receipt s p len xs e find ix (run p pid xs n k s) := by
  cases pre : prepare p pid xs s with
  | err c t =>
    have bad : ¬ rights s p xs e := by
      intro yes
      obtain ⟨u,ok⟩ := (LaneEndPrepare.spec ctx.front).iff.mpr yes
      rw [pre] at ok
      contradiction
    have fail : run p pid xs n k s = .err c t := LaneEndCounter.fail pre _
    exact LaneEndAdmission.receipt (LaneEndAdmission.reject ctx.front.many bad) fail
      (LaneEndQuiet.refused pre)
  | ok a t =>
    cases a
    obtain ⟨h,allowed,post⟩ := derive ctx pre size
    rw [run,MakerClock.bind pre]
    exact LaneEndOutcome.executeReceipt h ctx.canonical tag allowed ctx.slot post

end Program.LaneEndInvoke
