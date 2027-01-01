import LaneEndAliases

namespace Program.LaneEndProjected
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
open LaneEndAliases (Context)
variable {req : LaneEndHost.Request} {accounts post : List Raw} {logs : List Bytes}

/-- Repeated slots contain markers. Their data bytes are never projected as accounts. -/
structure Matches (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (keys : Nat → Key) (accounts : List Raw) : Prop where
  names : accounts.map (·.account.key) = (List.range xs.length).map keys
  original : BankOriginal.Unique xs → accounts = records s p xs

theorem original (canonical : BankAlias.Canonical xs keys) (unique : BankOriginal.Unique xs) :
    Matches s p xs keys (records s p xs) := by
  refine ⟨?_,fun _ => rfl⟩
  rw [records,List.map_map]
  apply List.map_congr_left
  intro i mem
  have hi := List.mem_range.mp mem
  exact canonical.named _ hi (unique _ hi)

theorem names (rows : Matches s p xs keys accounts)
    (distinct : (accounts.map (·.account.key)).Nodup) : BankAlias.Distinct keys xs.length := by
  rw [rows.names,List.Nodup,List.pairwise_map,List.pairwise_iff_getElem] at distinct
  intro i hi j lo
  have ne := distinct j i (by rw [List.length_range];omega) (by rw [List.length_range];omega) lo
  rw [List.getElem_range,List.getElem_range] at ne
  exact ne

theorem noDuplicates (ok : LaneEndHost.prepare e find ix accounts = some req) :
    (accounts.map (·.account.key)).Nodup := by
  unfold LaneEndHost.prepare at ok
  split at ok
  · simp only [Option.bind_eq_bind,LaneEndSelect.guarded] at ok
    exact ok.2.1
  · contradiction

theorem rejected (alias : ¬ BankOriginal.Unique xs) (canonical : BankAlias.Canonical xs keys)
    (rows : Matches s p xs keys accounts) :
    LaneEndHost.run e find ix accounts = none ∧ LaneEndHost.attempted e find ix accounts = [] := by
  cases choice : LaneEndHost.prepare e find ix accounts with
  | none =>
    unfold LaneEndHost.run LaneEndHost.attempted
    rw [choice]
    exact ⟨rfl,rfl⟩
  | some req =>
    exact (alias ((BankAlias.distinct canonical).mpr (names rows (noDuplicates choice)))).elim

def Result (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : FirmRule.Env) (find : List Bytes → Option Key) (accounts : List Raw) : SvmStep Unit → Prop
  | .ok _ post => BankOriginal.Unique xs ∧ accounts = records s p xs ∧
      Committed s post p len xs e find (message s p xs len)
  | .err c post => LaneEndHost.run e find (message s p xs len) accounts = none ∧
      traceOf post = traceOf (OwnerTriple.logged s
        (LaneEndHost.attempted e find (message s p xs len) accounts)) ∧
      OwnerReceipt.visible s (.err c post) = s

variable (ctx : Context s p len xs e find keys)
    (rows : Matches s p xs keys accounts)
include ctx rows

theorem complete : Result s p len xs e find accounts (LaneEnd.entry p s) := by
  by_cases unique : BankOriginal.Unique xs
  · have receipt := LaneEndSigned.complete ctx.input (ctx.original unique)
    rw [rows.original unique]
    cases step : LaneEnd.entry p s with
    | err c post => rw [step] at receipt;exact receipt
    | ok v post =>
      rw [step] at receipt
      exact ⟨unique,rfl,receipt⟩
  · obtain ⟨c,t,err,tr⟩ := LaneEndAliases.refused ctx unique
    obtain ⟨no,empty⟩ := rejected (e:=e) (find:=find) (ix:=message s p xs len) unique ctx.canonical rows
    rw [err,Result,empty]
    exact ⟨no,by simp [OwnerTriple.logged,tr],rfl⟩

theorem accepted :
    (∃ post logs, LaneEndHost.run e find (message s p xs len) accounts = some (post,logs)) ↔
      ∃ t, LaneEnd.entry p s = .ok () t ∧ BankAlias.Distinct keys xs.length ∧
        Committed s t p len xs e find (message s p xs len) := by
  have result := complete ctx rows
  cases step : LaneEnd.entry p s with
  | err c t =>
    rw [step,Result] at result
    simp [result.1]
  | ok v t =>
    rw [step,Result] at result
    obtain ⟨unique,same,out⟩ := result
    obtain ⟨logs,ok,_⟩ := out.recordsMatch
    rw [same]
    cases v
    exact ⟨fun _ => ⟨t,rfl,(BankAlias.distinct ctx.canonical).mp unique,out⟩,fun _ => ⟨_,logs,ok⟩⟩

theorem refused :
    LaneEndHost.run e find (message s p xs len) accounts = none ↔
      ∃ c t, LaneEnd.entry p s = .err c t ∧
        traceOf t = traceOf (OwnerTriple.logged s
          (LaneEndHost.attempted e find (message s p xs len) accounts)) ∧
        OwnerReceipt.visible s (LaneEnd.entry p s) = s := by
  have result := complete ctx rows
  cases step : LaneEnd.entry p s with
  | err c t =>
    rw [step,Result] at result
    exact ⟨fun _ => ⟨c,t,rfl,result.2⟩,fun _ => result.1⟩
  | ok v t =>
    rw [step,Result] at result
    obtain ⟨_,same,out⟩ := result
    obtain ⟨_,ok,_⟩ := out.recordsMatch
    simp [same,ok]

end Program.LaneEndProjected
