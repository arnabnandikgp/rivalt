import LaneEndFixed

namespace Program.LaneEndAliases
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
open LaneEndFront (rights prepare)
open LaneEndCompare (allowed)
open LaneEndResponse (witnesses forecast)
open BankTable (records)
open LaneEndOutcome (Receipt)
variable {find : List Bytes → Option Key} {ix : Bytes} {n : Ptr} {k : Bool} {z : LaneEndWitness.Extra} {op : SolanaM Unit}
open LaneEndBankRows (Prefix ptr)
open LaneEndPostSetup (execute)
open LaneEndRoute (remaining call)
variable {code : Ptr} {v w : SvmState}
open BankWire (message)
open LaneEndProbe (Failed)
open LaneEndOutcome (Committed)

structure Context (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : FirmRule.Env) (find : List Bytes → Option Key) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  room : 1456 < s.stackSp.toNat
  front : 6 ≤ xs.length → LaneEndUnique.Fixed xs →
    LaneEndFront.Context s p len (OwnerPair.program p xs len) xs e
  original : BankOriginal.Unique xs → LaneEndSigned.original s p len xs e find keys

variable (ctx : Context s p len xs e find keys)
    (alias : ¬ BankOriginal.Unique xs)

include ctx alias

theorem tail (many : 6 ≤ xs.length)
    (pre : prepare p (OwnerPair.program p xs len) xs s = .ok () t) (k : Bool) :
    Failed t (execute p xs (remaining xs) (OwnerPair.program p xs len) k) := by
  have room := ctx.room
  have fixed := LaneEndFixed.original ctx.input ctx.canonical many (by omega) pre
  have front := ctx.front many fixed
  have spec := LaneEndPrepare.spec front
  have fr := spec.frame t pre
  obtain ⟨_,_,_,_,m,_,_⟩ := spec.iff.mp ⟨t,pre⟩
  have search : LaneEndSeen.Search s t p len (remaining xs) (OwnerPair.program p xs len) xs 552 e :=
    ⟨ctx.input,fr,fixed,LaneEndRoute.count ctx.input many,keyAfter front.program fr,m.1.2.2.1⟩
  exact LaneEndAliasTail.silent search alias (by have := fr.level;omega) k

theorem tagged (many : 6 ≤ xs.length) (k : Bool) : Failed s (call p len xs k) := by
  cases pre : prepare p (OwnerPair.program p xs len) xs s with
  | err c t => exact ⟨c,t,LaneEndCounter.fail pre _,LaneEndQuiet.refused pre⟩
  | ok x t =>
    cases x
    obtain ⟨c,v,err,tr⟩ := tail ctx alias many pre k
    have room := ctx.room
    have fixed := LaneEndFixed.original ctx.input ctx.canonical many (by omega) pre
    have fr := (LaneEndPrepare.spec (ctx.front many fixed)).frame t pre
    exact ⟨c,v,by rw [call,LaneEndInvoke.run,MakerClock.bind pre,err],tr.trans fr.trace⟩

theorem refused : Failed s (LaneEnd.entry p) := by
  by_cases many : 6 ≤ xs.length
  · by_cases tag : ∃ k, (message s p xs len).take 8 = selector k
    · obtain ⟨k,hit⟩ := tag
      obtain ⟨c,t,err,tr⟩ := tagged ctx alias many k
      exact ⟨c,t,(LaneEndRoute.tagged ctx.input many hit).trans err,tr⟩
    · obtain ⟨c,err⟩ := LaneEndRoute.wrong ctx.input many tag
      exact ⟨c,s,err,rfl⟩
  · exact ⟨_,s,LaneEndRoute.few ctx.input (by omega),rfl⟩

end Program.LaneEndAliases
