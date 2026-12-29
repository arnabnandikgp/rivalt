import ObserveWire
import BankObservationCodes
import BankGovReject

namespace Program.BankRefreshWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open ObserveWire BankTrace BankWire
variable {xs : List SerializedAccSpec}

theorem reader (d m st a pid : Ptr) (k : UInt8) : Silent (Observe.inputs d m st a pid k) :=
  BankObservationQuiet.inputs ⟨d,m,st,a,0,0,pid⟩ k

theorem extraFund (m b pid : Ptr) : Silent (Observe.funding m b pid) :=
  BankObservationQuiet.funding ⟨0,m,0,0,b,0,pid⟩

theorem quiet (p pid n : Ptr) : Silent (surplus p pid n) := by
  unfold surplus
  dsimp only
  iterate 4
    apply BankTrace.bind (BankGovReject.next _)
    intro
  split
  · apply BankTrace.bind (reader _ _ _ _ _ _)
    intro
    apply BankTrace.bind (BankTrace.key _ _ _)
    exact fun _ _ => rfl
  apply BankTrace.bind (BankGovReject.next _)
  intro
  apply BankTrace.bind (reader _ _ _ _ _ _)
  intro
  apply BankTrace.bind (extraFund _ _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  exact fun _ _ => rfl

theorem rejected (p pid n : Ptr) (s : SvmState) :
    ∃ code v, surplus p pid n s = .err code v ∧ traceOf v = traceOf s := by
  have keep := quiet p pid n s
  cases eq : surplus p pid n s with
  | err c v => rw [eq] at keep;exact ⟨c,v,rfl,keep⟩
  | ok a v =>
    by_cases h : n = 5 <;> simp [surplus,bind_ok_iff,h,SolanaM.fail] at eq

abbrev required (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  ObserveWire.count (s.readU64 (OwnerPair.message p xs))

theorem advance {α β : Type} {op : SolanaM α} {v : α} (f : α → SolanaM β)
    (ok : op s = .ok v s) : (op >>= f) s = f v s := by
  simp only [Bind.bind,SolanaM.bind,ok]

theorem finish (p pid n k : Ptr) (s : SvmState) :
    (if k == 0 || n == k then Observe.entry p else do
      SolanaM.require (n >= k) Err.notEnoughAccountKeys
      surplus p pid k) s =
      if k = 0 ∨ n = k then Observe.entry p s
      else if k ≤ n then surplus p pid k s else .err Err.notEnoughAccountKeys s := by
  simp only [Bool.or_eq_true,beq_iff_eq]
  by_cases direct : k = 0 ∨ n = k
  · simp only [direct,ite_true]
  simp only [direct,ite_false,Bind.bind,SolanaM.bind,SolanaM.require,decide_eq_true_eq,ge_iff_le]
  by_cases fits : k ≤ n
  · simp only [fits,ite_true,SolanaM.pure]
  simp only [fits,ite_false,SolanaM.fail]

theorem dispatch (p q n len : Ptr) (s : SvmState) :
    (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      let k := ObserveWire.count (← rawLoadU64 (q+8))
      if k == 0 || n == k then Observe.entry p else
        SolanaM.require (n >= k) Err.notEnoughAccountKeys
        surplus p (q+8+len) k) s =
      let k := ObserveWire.count (s.readU64 (q+8))
      if 8 ≤ len then
        if k = 0 ∨ n = k then Observe.entry p s
        else if k ≤ n then surplus p (q+8+len) k s else .err Err.notEnoughAccountKeys s
      else .err Err.invalidInstructionData s := by
  by_cases wide : 8 ≤ len
  · have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    have read : rawLoadU64 (q+8) s = .ok (s.readU64 (q+8)) s := rfl
    rw [advance _ allow,advance _ read]
    simp only [wide,ite_true]
    exact finish _ _ _ _ _
  simp only [Bind.bind,SolanaM.bind,SolanaM.require,ge_iff_le,decide_eq_true_eq,
    wide,ite_false,SolanaM.fail]

theorem route (wire : ValidSerializedInput s p xs len) :
    ObserveWire.entry p s =
      if 8 ≤ len then
        if required s p xs = 0 ∨ UInt64.ofNat xs.length = required s p xs then Observe.entry p s
        else if required s p xs ≤ UInt64.ofNat xs.length then
          surplus p (OwnerPair.program p xs len) (required s p xs) s
        else .err Err.notEnoughAccountKeys s
      else .err Err.invalidInstructionData s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using wire.skipAccounts_valid 0 (Nat.zero_le _)
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have size : rawLoadU64 (afterAccsPtr p xs) s = .ok len s := by
    simp only [rawLoadU64,wire.ixLenEq]
  unfold ObserveWire.entry
  rw [advance _ num,first,advance _ after,advance _ size]
  exact dispatch p (afterAccsPtr p xs) (UInt64.ofNat xs.length) len s

theorem setup (wire : ValidSerializedInput s p xs len) (wide : 8 ≤ len)
    (other : required s p xs = 0) : ObserveWire.entry p s = Observe.entry p s := by
  rw [route wire,ite_eq_left wide,ite_eq_left (Or.inl other)]

end Program.BankRefreshWire
