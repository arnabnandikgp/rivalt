import LaneEndExecute

namespace Program.LaneEndBankRead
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

def Writes (a c : Option Nat) (i : Nat) :=
  i = 1 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ a = some i ∨ c = some i

theorem rows (many : 6 ≤ xs.length) :
    records s p xs = record s p xs 0 :: record s p xs 1 :: record s p xs 2 ::
      record s p xs 3 :: record s p xs 4 :: record s p xs 5 :: tail s p xs := by
  have head : (records s p xs).take 6 =
      [record s p xs 0,record s p xs 1,record s p xs 2,record s p xs 3,record s p xs 4,record s p xs 5] := by
    rw [records,← List.map_take,List.take_range,Nat.min_eq_left many]
    rfl
  have eq := List.take_append_drop 6 (records s p xs)
  rw [head] at eq
  exact eq.symm

theorem readAt (atRow : At t (ptr p xs i) used row)
    (size : (record s p xs i).data.length = used) :
    record t p xs i = {record s p xs i with data := row.data} := by
  have bytes := BankWire.readback _ _ _ atRow.image
  rw [atRow.size,← size,BankTable.size] at bytes
  exact congrArg (fun d => {record s p xs i with data := d}) bytes

theorem budgetSize (size : ma.data.length = 76) (y : State) :
    (writeBudget ma y).data.length = 76 := by
  rw [writeBudget,LaneEndField.len,LaneEndField.len (by omega),size]
  rw [LaneEndField.len (by omega),size]
  decide

variable (h : Prefix s p len xs)
    (canonical : BankAlias.Canonical xs keys)

include h canonical
theorem different (hi : i < xs.length) (hj : j < xs.length)
    (eq : name s p xs i = name s p xs j) : i = j := by
  have distinct := (BankAlias.distinct canonical).mp h.fresh
  have a : name s p xs i = keys i := canonical.named i hi (h.fresh _ hi)
  have b : name s p xs j = keys j := canonical.named j hj (h.fresh _ hj)
  rw [a,b] at eq
  rcases Nat.lt_trichotomy i j with lt|same|gt
  · exact (distinct j hj i lt eq).elim
  · exact same
  · exact (distinct i hi j gt eq.symm).elim

theorem nodup : ((records s p xs).map (·.account.key)).Nodup := by
  rw [records,List.map_map,List.Nodup,List.pairwise_map]
  refine List.pairwise_lt_range.imp_of_mem ?_
  intro i j left right lt same
  have := different h canonical (List.mem_range.mp left) (List.mem_range.mp right) same
  omega

omit canonical
variable (out : Completed s t p xs a c x y)
include out
theorem only : BankRegion.Only s t p xs (Writes a c) := by
  intro q high keep
  have many := h.many
  have excluded (i : Nat) (hi : i < xs.length) (write : Writes a c i) :
      ¬ inSpanNat (ptr p xs i) (record s p xs i).data.length q := by
    rw [BankTable.size]
    exact keep i hi write
  refine out.keep q high (by rw [← h.bs];exact excluded 1 (by omega) (.inl rfl))
    (by rw [← h.ms];exact excluded 3 (by omega) (by simp [Writes]))
    (by rw [← h.ls];exact excluded 4 (by omega) (by simp [Writes]))
    (by rw [← h.ps];exact excluded 5 (by omega) (by simp [Writes])) ?_ ?_
  · intro i eq
    obtain ⟨_,hi,size,_⟩ := out.residual i eq
    rw [← size]
    exact excluded i hi (by simp [Writes,eq])
  · intro i eq
    obtain ⟨_,hi,size,_⟩ := out.balances i eq
    rw [← size]
    exact excluded i hi (by simp [Writes,eq])

theorem preserve :
    BankRetain.Preserved s t p xs len (Writes a c) ∧ MakerReadback.Balances s t p xs := by
  have preserved := BankRetain.preserve (table h) (only h out)
  refine ⟨preserved,?_⟩
  intro i hi
  exact (BankOwnerNames.balance preserved.serialized (BankTable.member hi) (h.fresh i hi)).trans
    (BankOwnerNames.balance h.input.wire (BankTable.member hi) (h.fresh i hi)).symm

theorem other (hi : i < xs.length) (fixed : i = 0 ∨ i = 2) :
    record t p xs i = record s p xs i := by
  apply (preserve h out).1.sameRecord i hi
  unfold Writes
  rintro (one|three|four|five|r|l)
  · omega
  · omega
  · omega
  · omega
  · have := (out.residual i r).1;omega
  · have := (out.balances i l).1;omega

theorem fixed :
    records t p xs = [record s p xs 0,writeBudget (record s p xs 1) y,record s p xs 2,
      writeMargin (record s p xs 3) y,writeLane (record s p xs 4) y,writePos (record s p xs 5) y] ++
        tail t p xs := by
  have many := h.many
  have bs : At t (ptr p xs 1) 76 (writeBudget (record s p xs 1) y) :=
    ⟨out.allocation,budgetSize h.bs y⟩
  rw [rows many,other h out (i:=0) (by omega) (.inl rfl),other h out (i:=2) (by omega) (.inr rfl),
    readAt bs h.bs,readAt out.margin h.ms,readAt out.book h.ls,readAt out.position h.ps]
  rfl

end Program.LaneEndBankRead
