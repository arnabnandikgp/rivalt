import BankReleaseRegisters

namespace Program.BankReleaseLocator
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness BankReleaseCarry
open BankReleasePrevious BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive
open BankReleaseFunded TickMemberRead
open scoped Classical
variable {ctx left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {a : Accounts} {z fin : SvmState} {depth : Nat} {tail : List Raw} {visits : List Key}

open BankReleaseFrame
open WideMemory (value)
variable {lp : Ptr} {vault : Ptr}

open BankReleaseRegisters
open BankWithdrawalTable (segment)
open CollectPoolLocator (Located)
variable {m : Nat} {name : Key} {raw : Raw}

/-- Resolve only original serialized slots after the seven fixed accounts.
A reader matching the same data at some other offset is not sufficient. -/
def findSlot (xs : List SerializedAccSpec) (keys : Nat → Key) (name : Key) :=
  (List.range' 7 (xs.length-7)).find? (fun i => keys i == name)

def ptr (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key) (name : Key) :=
  match findSlot xs keys name with
  | none => 0
  | some i => AccountView.dataPtr (accPtr p xs i)

theorem index (dist : BankAlias.Distinct keys xs.length)
    (lo : 7 ≤ i) (hi : i < xs.length) : findSlot xs keys (keys i) = some i := by
  cases hit : findSlot xs keys (keys i) with
  | none =>
    have inside : i ∈ List.range' 7 (xs.length-7) :=
      List.mem_range'.mpr ⟨i-7,by omega,by simp;omega⟩
    have no := List.find?_eq_none.mp hit i inside
    simp at no
  | some j =>
    obtain ⟨k,lt,atIdx⟩ := List.mem_range'.mp (List.mem_of_find?_eq_some hit)
    simp only [Nat.one_mul] at atIdx
    have eq : keys j = keys i := by
      have selected := List.find?_some hit
      exact beq_iff_eq.mp selected
    rcases Nat.lt_trichotomy i j with a|a|a
    · exact (dist j (by omega) i a eq.symm).elim
    · rw [a]
    · exact (dist i hi j a eq).elim

theorem identity (dist : BankAlias.Distinct keys xs.length) (lo : 7 ≤ i) (hi : i < xs.length) :
    ptr p xs keys (keys i) = AccountView.dataPtr (accPtr p xs i) := by
  rw [ptr,index dist lo hi]

theorem located (wire : BankObserved.Input s p xs len)
    (canon : BankAlias.Canonical xs keys) (dist : BankAlias.Distinct keys xs.length)
    (lo : 7 ≤ i) (hi : i+m ≤ xs.length) :
    Located (ptr p xs keys) (accPtr p xs i) (segment s p xs i m) := by
  induction m generalizing i with
  | zero => trivial
  | succ m ih =>
    have idx : i < xs.length := by omega
    have orig := (BankAlias.distinct canon).mpr dist i idx
    rw [segment,List.range'_succ,List.map_cons,Located,
      BankWithdrawalSlot.following wire idx orig (initial s)]
    have name : (BankTable.record s p xs i).account.key = keys i := canon.named i idx orig
    exact ⟨by rw [name];exact identity dist lo idx,ih (by omega) (by omega)⟩

abbrev ledger (p : Ptr) (xs : List SerializedAccSpec) := AccountView.dataPtr (accPtr p xs 6)

variable (h : RuntimePages s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem lookup (sel : RiskWire.lookup (witnesses s p xs) name = some raw) :
    ∃ j, 7 ≤ j ∧ j < xs.length ∧ ptr p xs keys name = AccountView.dataPtr (accPtr p xs j) ∧
      BankTable.record s p xs j = raw := by
  obtain ⟨j,lo,hi,key,eq⟩ := BankReleaseLookup.index h.canonical start.ready.2.2.1 sel
  exact ⟨j,lo,hi,by rw [← key];exact identity start.ready.2.2.1 lo hi,eq⟩

theorem afterLedger (sel : RiskWire.lookup (witnesses s p xs) name = some raw) :
    (ledger p xs).toNat+76 ≤ (ptr p xs keys name).toNat := by
  obtain ⟨j,lo,hi,eq,_⟩ := lookup h start sel
  have tab := BankReleaseRegisters.original h start
  have sz : (descriptor xs 6).dataLen.toNat = 76 := start.ready.2.2.2.1.ledger.width
  have low := BankRegion.ends tab (i := 6) (by omega) (by omega : 6 < j) (by omega)
  have pos := BankRegion.offset tab hi
  rw [sz] at low
  rw [eq]
  exact Nat.le_trans low (by rw [show (AccountView.dataPtr (accPtr p xs j)).toNat = _ from pos];omega)

theorem apart {key : Key} {other : Raw} (sel : RiskWire.lookup (witnesses s p xs) name = some raw)
    (hit : RiskWire.lookup (witnesses s p xs) key = some other) (diff : name ≠ key) :
    (ptr p xs keys name).toNat + raw.data.length ≤ (ptr p xs keys key).toNat ∨
    (ptr p xs keys key).toNat + other.data.length ≤ (ptr p xs keys name).toNat := by
  have tab := BankReleaseRegisters.original h start
  obtain ⟨i,_,hi,ei,rfl⟩ := lookup h start sel
  obtain ⟨j,_,hj,ej,rfl⟩ := lookup h start hit
  rw [ei,ej,BankTable.size,BankTable.size]
  have a := (BankTable.bound tab hi).data
  have b := (BankTable.bound tab hj).data
  rcases Nat.lt_trichotomy i j with lt|eq|lt
  · have f := BankRegion.ends tab hi lt (Nat.le_of_lt hj)
    change (AccountView.dataPtr (accPtr p xs i)).toNat+_ ≤ _ at f
    omega
  · subst j
    exact (diff ((RiskWire.lookup_bound sel).2.symm.trans (RiskWire.lookup_bound hit).2)).elim
  · have f := BankRegion.ends tab hj lt (Nat.le_of_lt hi)
    change (AccountView.dataPtr (accPtr p xs j)).toNat+_ ≤ _ at f
    omega

end Program.BankReleaseLocator
