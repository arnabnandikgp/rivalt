import LaneEndBankRead

namespace Program.LaneEndReadExtra
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys
variable {p len n pid : Ptr} {xs : List SerializedAccSpec} {i j used : Nat}
    {e : FirmRule.Env} {find : List Bytes → Option Key}

open LaneEndBankRows
open LaneEndCredit (Ledger pay limit)
open LaneEndLedger (ledger)
open LaneEndLookup (tail)
variable {atoms : Ptr} {cash row : Raw} {paid : Ledger} {v w : SvmState}

open LaneEndRule (State settle withdrawable)
open LaneEndCarryTail (base afterPayment)
open LaneEndAfterPay (Prepared Denied pending allows)
open LaneEndMoney (credit)
open LaneEndCarry (Terms amount)
variable {old : Ledger} {y : State} {k : Bool} {logs : List Bytes}
open LaneEndRowBank (Selected state rowOp due ready finish)
variable {x : State} {a c : Option Nat}
open LaneEndOutput (Completed)
open LaneEndResponse (Response witnesses forecast)
open LaneEndAfterPay (silent)
open LaneEndRowBank (fraction)
variable {op : SolanaM Unit} {z : LaneEndWitness.Extra}
open LaneEndResponse (name)
open BankTable (records)
variable {keys : Nat → Key} {ix : Bytes}

open LaneEndBankRead (different readAt)
open LaneEndWitness (Extra)
open LaneEndSelect (ownerOnly funded)
variable {id : Key} {rows : List Raw}

theorem selected (choice : LaneEndWitness.read e find ma pos rows = some z)
    (matchKey : z.residual = some id) :
    read pos.data 149 8 ≠ 0 ∧
      ∃ r ∈ rows, r.account.key = id ∧ read r.data 92 8 = z.sequence := by
  rw [← LaneEndSelect.comparison] at choice
  unfold LaneEndSelect.select at choice
  by_cases zero : read pos.data 149 8 = 0
  · simp only [ite_eq_left zero,Option.bind_eq_bind] at choice
    have eq : LaneEndWitness.empty = z := Option.some.inj (LaneEndSelect.guarded.mp choice).2
    subst z
    cases matchKey
  simp only [ite_eq_right zero,Option.bind_eq_bind] at choice
  obtain ⟨r,req,next⟩ := Option.bind_eq_some_iff.mp choice
  obtain ⟨_,_,hit,_⟩ := LaneEndSelect.owner.mp req
  refine ⟨zero,r,List.mem_of_find?_eq_some hit,?_⟩
  have step := (LaneEndSelect.guarded.mp next).2
  split at step
  · have eq : ownerOnly r = z := Option.some.inj (LaneEndSelect.guarded.mp step).2
    subst z
    exact ⟨Option.some.inj matchKey,rfl⟩
  · obtain ⟨l,_,done⟩ := Option.bind_eq_some_iff.mp step
    have eq : funded r l = z := Option.some.inj (LaneEndSelect.guarded.mp done).2
    subst z
    exact ⟨Option.some.inj matchKey,rfl⟩

theorem member (mem : row ∈ tail s p xs) :
    ∃ i, 5 < i ∧ i < xs.length ∧ record s p xs i = row := by
  rw [tail,records,← List.map_drop,List.range_eq_range',List.drop_range'] at mem
  obtain ⟨i,hi,same⟩ := List.mem_map.mp mem
  obtain ⟨j,hj,rfl⟩ := List.mem_range'.mp hi
  exact ⟨_,by omega,by omega,same⟩

variable (h : Prefix s p len xs) (canonical : BankAlias.Canonical xs keys)
include h canonical

theorem sequence (choice : witnesses s p xs e find = some z)
    (ok : settle (forecast s p xs z) k = some y)
    (hi : i < xs.length) (matchKey : z.residual = some (name s p xs i)) :
    y.money.residualSeq = read (record s p xs i).data 92 8 + 1 := by
  obtain ⟨nz,r,mem,key,seq⟩ := selected choice matchKey
  obtain ⟨j,_,hj,rfl⟩ := member mem
  have eq := different h canonical hj hi key
  subst j
  obtain ⟨_,_,_,release,rfl⟩ := LaneEndRule.decision.mp ok
  have step := ((LaneEndMoney.normalization release).2.1 (Nat.pos_of_ne_zero nz)).2.1
  rw [seq]
  exact step

theorem lookup (bound : ∀ j, a = some j → j < xs.length)
    (hi : i < xs.length) : some (name s p xs i) = a.map (name s p xs) ↔ a = some i := by
  cases a with
  | none => simp
  | some j =>
    simp only [Option.map_some,Option.some.injEq]
    exact ⟨fun key => (different h canonical hi (bound j rfl) key).symm,
      fun eq => congrArg (name s p xs) eq.symm⟩

variable (choice : witnesses s p xs e find = some z)
    (ok : settle (forecast s p xs z) k = some y)
    (r : a.map (name s p xs) = z.residual) (l : c.map (name s p xs) = z.cash)
    (out : Completed s t p xs a c (forecast s p xs z) y)
include choice ok r l out

theorem projected (lo : 5 < i) (hi : i < xs.length) :
    record t p xs i = LaneEndWitness.write z y (record s p xs i) := by
  have first := lookup h canonical (a:=a) (fun j eq => (out.residual j eq).2.1) hi
  have second := lookup h canonical (a:=c) (fun j eq => (out.balances j eq).2.1) hi
  rw [r] at first
  rw [l] at second
  unfold name at first second
  unfold LaneEndWitness.write
  by_cases residual : a = some i
  · have hit := first.mpr residual
    obtain ⟨_,_,size,im⟩ := out.residual i residual
    rw [ite_eq_left hit,readAt im size,sequence h canonical choice ok hi hit.symm]
    rfl
  rw [ite_eq_right (mt first.mp residual)]
  by_cases cash : c = some i
  · obtain ⟨_,_,size,im⟩ := out.balances i cash
    rw [ite_eq_left (second.mpr cash),readAt im size]
    rfl
  rw [ite_eq_right (mt second.mp cash)]
  exact (LaneEndBankRead.preserve h out).1.sameRecord i hi (by
    unfold LaneEndBankRead.Writes
    simp only [residual,cash,or_false]
    omega)

theorem all :
    tail t p xs = (tail s p xs).map (LaneEndWitness.write z y) := by
  rw [tail,tail,records,records,← List.map_drop,← List.map_drop,List.map_map]
  refine List.map_congr_left ?_
  intro i hi
  rw [List.range_eq_range',List.drop_range'] at hi
  obtain ⟨j,hj,rfl⟩ := List.mem_range'.mp hi
  exact projected h canonical choice ok r l out (by omega) (by omega)

end Program.LaneEndReadExtra
