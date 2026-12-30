import LaneEndBeforeLog

namespace Program.LaneEndAliasTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
variable {m p l q r f pid a d n len prior atoms : Ptr} {id : Key}
    {xs : List SerializedAccSpec} {i j used : Nat} {k : Bool}
    {e : FirmRule.Env} {find : List Bytes → Option Key}
open LaneEndProbe (Failed readonly)
open LaneEndAliasSeek (Hit)
open LaneEndBankRows (ptr)
variable {v w : SvmState} {sz : Nat} {op : SolanaM Unit}
open LaneEndSeen (Search Seen margin later seen address)
open LaneEndLedgerView (first last)
open LaneEndCashFind (buf)
open LaneEndCarry (amount count finalize)
open LaneEndStages (rowStep payIfDue)
open LaneEndCounter (fail)
open BankTrace (Silent)
open LaneEndPostSetup (execute)
open LaneEndFrontGate (release gate)

variable (ctx : Search s t p len n pid xs used e)
    (alias : ¬ BankOriginal.Unique xs) (space : 224 ≤ t.stackSp.toNat)
include ctx alias space

theorem row (f : Ptr) :
    Failed t (do
      let r ← inputAddr (← LaneEndResidual.residual (accPtr p xs 5) n (ptr p xs 3) pid) 100
      rowStep (accPtr p xs 3) (accPtr p xs 5) r f n pid) := by
  rcases LaneEndSeen.owner ctx (by omega) with ⟨c,u,err,tr⟩|⟨r,u,ok,fr,seen⟩
  · unfold LaneEndLookup.run at err
    exact ⟨c,u,fail err _,tr⟩
  unfold LaneEndLookup.run at ok
  rcases readonly (address r 100) u with ⟨c,err⟩|⟨b,hit⟩
  · exact ⟨c,u,by rw [MakerClock.bind ok,fail err],fr.trace⟩
  have level := fr.level
  obtain ⟨c,v,err,tr⟩ := LaneEndBeforeLog.row (later ctx fr) seen alias (by omega) f b
  exact ⟨c,v,by rw [MakerClock.bind ok,MakerClock.bind hit,err],tr.trans fr.trace⟩

theorem valid (small : n ≤ 64)
    (pass : LaneEndResidual.validate (accPtr p xs 5) n 0 t = .ok () t) :
    Failed t (release p xs n pid) := by
  by_cases z : t.readU64 (ptr p xs 5+149) = 0
  · have nz : n ≠ 0 := by
      intro zero
      have many := ctx.size
      rw [zero] at many
      exact alias (LaneEndUnique.none ctx.fixed many.symm)
    exact ⟨6028,t,LaneEndStages.extraWithoutFraction small pass z nz,rfl⟩
  unfold ptr at z
  unfold Failed release
  rw [LaneEndStages.released small pass rfl z]
  split
  · exact row ctx alias space _
  · exact ⟨6012,t,rfl,rfl⟩

theorem refused : Failed t (release p xs n pid) := by
  by_cases small : n ≤ 64
  · have test := LaneEndMarkers.exactStep (i:=5) (seen:=0) (n:=n)
      ctx.input ctx.frame (Nat.le_of_eq ctx.size) rfl
    cases marker : LaneEndMarkers.check xs 5 0 n.toNat with
    | ok v =>
      rw [marker] at test
      exact valid ctx alias space small test
    | error c =>
      rw [marker] at test
      change LaneEndResidual.validate (accPtr p xs 5) n 0 t = .err c t at test
      have ok : SolanaM.require (n <= 64) 6011 t = .ok () t := by rw [decide_eq_true small];rfl
      refine ⟨c,t,?_,rfl⟩
      rw [release,LaneEndStages.parts,LaneEndStages.release,MakerClock.bind ok,fail test]
  · exact ⟨6011,t,LaneEndFrontGate.tooMany small,rfl⟩

theorem silent (k : Bool) : Failed t (execute p xs n pid k) := by
  have test : gate p xs k t = .err 6012 t ∨ gate p xs k t = .ok () t := by
    rw [gate,LaneEndGate.gate,OwnerProof.test]
    split <;> simp
  rcases test with err|ok
  · unfold gate ptr at err
    exact ⟨6012,t,by rw [execute,LaneEndZero.execute,fail err],rfl⟩
  obtain ⟨c,v,no,tr⟩ := refused ctx alias space
  exact ⟨c,v,by rw [LaneEndExecute.joined ok,fail no],tr⟩

end Program.LaneEndAliasTail
