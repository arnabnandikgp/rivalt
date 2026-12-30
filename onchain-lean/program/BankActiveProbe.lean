import BankActiveShort

namespace Program.BankActiveProbe
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open ActivateWire
variable {xs : List SerializedAccSpec} {i : Nat}

/-- Both outcomes leave the complete machine state unchanged. -/
def ReadOnly {α : Type} (op : SolanaM α) : Prop :=
  ∀ v, match op v with
    | .ok _ w => w = v
    | .err _ w => w = v

theorem bind {α β : Type} {op : SolanaM α} {f : α → SolanaM β}
    (read : ReadOnly op) (next : ∀ x, ReadOnly (f x)) : ReadOnly (op >>= f) := by
  intro v
  have a := read v
  simp only [Bind.bind,SolanaM.bind]
  cases eq : op v with
  | err => rw [eq] at a;exact a
  | ok x w =>
    rw [eq] at a
    change w = v at a
    subst w
    exact next x v

theorem check (value : Bool) (code : Ptr) : ReadOnly (SolanaM.require value code) := by
  intro v
  cases value <;> rfl

theorem dry (q : Ptr) : ReadOnly (witness q) := by
  unfold witness remaining requireNonDup AccountView.requireNonDup
  iterate 2
    apply bind
    · apply bind (fun _ => rfl)
      exact fun _ => check _ _
    intro
  apply bind (fun _ => rfl)
  exact fun _ => check _ _

theorem cursor (q : Ptr) : ReadOnly (AccountView.nextCursor q) := by
  unfold AccountView.nextCursor
  apply bind (fun _ => rfl)
  intro a
  split <;> exact fun _ => rfl

theorem unchanged (q : Ptr) : ReadOnly (four q) := by
  unfold four
  iterate 3
    apply bind (dry _)
    intro
    apply bind (cursor _)
    intro
  exact dry _

theorem pass (h : BankObserved.Input s p xs len) (inside : i < xs.length)
    (field : BankObserved.Field xs i 59 (BankObserved.receiver s p xs len)) :
    witness (accPtr p xs i) s = .ok () s := by
  have valid := BankDescriptor.valid h inside
  rw [ValidAccSlot,ite_eq_right (by simp [field.original])] at valid
  have size : s.readU64 (accPtr p xs i + ABI.accDataLenOffset) = 59 :=
    valid.2.2.2.2.2.2.2.1.trans (UInt64.toNat_inj.mp field.width)
  simp only [witness,remaining,requireNonDup,AccountView.requireNonDup,AccountView.dataLen,
    Bind.bind,SolanaM.bind,SolanaM.require,rawLoadU8,rawLoadU64,valid.1,size,
    beq_self_eq_true,Bool.true_or,ite_true,SolanaM.pure]

theorem passAll (h : BankObserved.Input s p xs len) (count : xs.length = 14)
    (body : BankActiveRequired.Body xs (BankObserved.receiver s p xs len)) :
    four (accPtr p xs 10) s = .ok () s := by
  have one (i : Nat) (lo : 10 ≤ i) (hi : i < 14) :=
    pass h (by omega : i < xs.length) (body.counters i lo hi)
  simp only [four,Bind.bind,SolanaM.bind,one 10 (by decide) (by decide),
    h.wire.nextCursor_at (k := 10) (by omega),show 10+1 = 11 by rfl,
    one 11 (by decide) (by decide),h.wire.nextCursor_at (k := 11) (by omega),
    show 11+1 = 12 by rfl,one 12 (by decide) (by decide),
    h.wire.nextCursor_at (k := 12) (by omega),show 12+1 = 13 by rfl,
    one 13 (by decide) (by decide)]

end Program.BankActiveProbe
